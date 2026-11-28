`timescale 1ns/1ps

module factorial_fpga_tb;
    reg clk = 0;
    always #10 clk = ~clk;

    reg reset_n = 0, write_valid = 0, upload_done = 0, read_enable = 0;
    reg [14:0] write_addr = 0;
    reg [87:0] write_data = 0;
    reg [8:0] read_addr = 0;
    wire [63:0] read_data;
    wire ready;
    wire [1:0] state;
    wire [2:0] error;
    reg debug_pause = 0;
    WASM_TOP dut (
        .i_clk(clk), .i_rst_n(reset_n), .o_ERROR(error), .o_work_state(state),
        .i_instr_mem_wr_vld(write_valid), .o_instr_mem_wr_rdy(ready),
        .i_instr_mem_wr_addr(write_addr), .i_instr_mem_wr_data(write_data),
        .i_instr_mem_wr_finish(upload_done), .i_line_mem_rd_rdy(read_enable),
        .i_line_mem_rd_addr(read_addr), .o_line_mem_rd_data(read_data),
        .i_scl(1'b1), .i_sda(1'b1), .o_sda(), .i_debug_ena(debug_pause)
    );

    reg [7:0] image [0:1023];
    reg [63:0] result, marker;
    string filename;
    integer bytes, result_global, row, lane, cycles;
    integer operand_peak = 0, control_peak = 0;
    reg [7:0] target_opcode;
    reg probe, decoded_target = 0;
    reg [2:0] working_errors = 0;
    integer unreachable_pc = -1;
    reg check_returns;
    integer expected_returns, executed_returns = 0;
    reg [63:0] expected_value;

    reg pause_checked = 0;
    reg [17:0] paused_fetch_pc, paused_exec_pc;
    reg [6:0] paused_control_depth, paused_operand_depth;

    always @(posedge clk)
        if (reset_n && dut.shift_vld && dut.return_instr_v)
            executed_returns = executed_returns + 1;

    // Pause before the commit edge for the first active explicit return.
    initial if ($test$plusargs("PAUSE_AT_RETURN")) begin
        @(posedge upload_done);
        wait (dut.return_instr_e && dut.block_valid && state == 2'b01);
        @(negedge clk);
        debug_pause = 1;
        #1;
        paused_fetch_pc = dut.read_pointer;
        paused_exec_pc = dut.read_pointer_e;
        paused_control_depth = dut.u_control_stack.top_pointer;
        paused_operand_depth = dut.u_operand_stack.top_pointer;
        repeat (3) begin
            @(posedge clk);
            #1;
            if (state !== 2'b01 || dut.return_instr_e !== 1'b1 || dut.return_instr_v !== 1'b0 ||
                dut.read_pointer !== paused_fetch_pc || dut.read_pointer_e !== paused_exec_pc ||
                dut.u_control_stack.top_pointer !== paused_control_depth ||
                dut.u_operand_stack.top_pointer !== paused_operand_depth)
                $fatal(1, "Return advanced or was lost during debug pause");
        end
        @(negedge clk);
        debug_pause = 0;
        pause_checked = 1;
    end

    task automatic read_global(input integer index, output reg [63:0] value);
        begin
            @(negedge clk);
            read_enable = 1;
            read_addr = 9'h100 + index;
            @(posedge clk);
            #1 value = read_data;
        end
    endtask

    initial begin
        probe = $value$plusargs("PROBE_OP=%h", target_opcode);
        check_returns = $value$plusargs("RETURN_COUNT=%d", expected_returns);
        if (check_returns && !$value$plusargs("EXPECTED64=%h", expected_value))
            $fatal(1, "Return check requires EXPECTED64");
        if (!$value$plusargs("IMAGE=%s", filename) ||
            !$value$plusargs("BYTES=%d", bytes) ||
            !$value$plusargs("RESULT_GLOBAL=%d", result_global))
            $fatal(1, "Expected IMAGE, BYTES and RESULT_GLOBAL");
        if (bytes < 8 || bytes > 1024 || result_global < 0 || result_global > 6)
            $fatal(1, "Invalid input size or global index");
        $readmemh(filename, image, 0, bytes - 1);
        repeat (5) @(negedge clk);
        reset_n = 1;
        for (row = 0; row < (bytes+10)/11; row = row+1) begin
            @(negedge clk);
            if (ready !== 1'b1)
                $fatal(1, "Upload interface not ready");
            write_valid = 1;
            write_addr = row;
            write_data = 0;
            for (lane = 0; lane < 11 && row*11+lane < bytes; lane = lane+1)
                write_data[lane*8+:8] = image[row*11+lane];
        end
        @(negedge clk);
        write_valid = 0;
        repeat (4) @(negedge clk);
        upload_done = 1;

        for (cycles = 0; cycles < 4000; cycles = cycles+1) begin
            @(negedge clk);
            if (state === 2'b11) begin
                if (check_returns) begin
                    if ($test$plusargs("PAUSE_AT_RETURN") && !pause_checked)
                        $fatal(1, "Module finished before paused return resumed");
                    if (working_errors !== 0 || error !== 0 || unreachable_pc != -1)
                        $fatal(1, "Return raised a guest error or executed unreachable");
                    if (dut.u_control_stack.top_pointer !== 0 ||
                        dut.u_control_stack.function_pointer_list_pointer !== 0 ||
                        dut.u_operand_stack.top_pointer !== 0)
                        $fatal(1, "Unbalanced stacks at module completion: control=%0d function=%0d operand=%0d",
                               dut.u_control_stack.top_pointer, dut.u_control_stack.function_pointer_list_pointer,
                               dut.u_operand_stack.top_pointer);
                    read_global(result_global, result);
                    read_global(result_global+1, marker);
                    if (result !== expected_value || marker !== 64'h5a17 ||
                        executed_returns != expected_returns)
                        $fatal(1, "Expected result=%h returns=%0d; got result=%h marker=%h returns=%0d",
                               expected_value, expected_returns, result, marker, executed_returns);
                    $display("PASS result=%h returns=%0d working_cycles=%0d", result, executed_returns, cycles);
                    $finish;
                end
                if (probe) begin
                    $write("OBS finish decode=%b working=%b finish=%b unreachable_pc=%0d cycles=%0d ",
                           decoded_target, working_errors, error, unreachable_pc, cycles);
                    read_global(result_global, result);
                    read_global(result_global+1, marker);
                    $display("result=%08h marker=%08h", result[31:0], marker[31:0]);
                    $finish;
                end
                if (error !== 0)
                    $fatal(1, "Finish error %b", error);
                read_global(result_global, result);
                read_global(result_global+1, marker);
                if (result !== 64'd120 || marker !== 64'h5a17)
                    $fatal(1, "Unexpected result=%h marker=%h", result, marker);
                $display("PASS %s factorial(5)=%0d marker=0x%04h working_cycles=%0d operand_peak=%0d control_peak=%0d",
                         filename, result, marker[15:0], cycles, operand_peak, control_peak);
                $finish;
            end else if (state !== 2'b01 || (!probe && error !== 0)) begin
                $fatal(1, "Execution state %b error %b", state, error);
            end else begin
                working_errors = working_errors | error;
                if (dut.shift_vld && dut.code_content_running_d &&
                    dut.opcode_d === target_opcode)
                    decoded_target = 1;
                if (dut.unreachable_instr_v)
                    unreachable_pc = dut.read_pointer_e;
                if (dut.alu_fpu_select_e !== 1'b0)
                    $fatal(1, "Unexpected floating-point operation in an integer fixture");
                if ($isunknown(dut.u_operand_stack.top_pointer) ||
                    $isunknown(dut.u_control_stack.top_pointer))
                    $fatal(1, "Unknown stack pointer");
                if (dut.u_operand_stack.top_pointer > operand_peak)
                    operand_peak = dut.u_operand_stack.top_pointer;
                if (dut.u_control_stack.top_pointer > control_peak)
                    control_peak = dut.u_control_stack.top_pointer;
            end
        end
        if (probe) begin
            $display("OBS timeout decode=%b working=%b finish=- unreachable_pc=%0d cycles=%0d result=- marker=-",
                     decoded_target, working_errors, unreachable_pc, cycles);
            $finish;
        end
        $fatal(1, "Module did not finish within 4000 cycles");
    end
endmodule
