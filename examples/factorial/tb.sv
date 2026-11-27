`timescale 1ns/1ps
`include "wasm_defines.vh"

module tb_factorial;
    reg clk = 0;
    always #10 clk = ~clk; // 20 ns imposed clock period.
    reg reset_n = 0;
    reg write_valid = 0, upload_done = 0, read_enable = 0;
    reg [14:0] write_address = 0;
    reg [63:0] write_data = 0;
    reg [8:0] read_address = 0;
    wire write_ready;
    wire [31:0] read_data;
    wire [1:0] state;
    wire [2:0] error;

    WASM_TOP dut (
        .i_clk(clk), .i_rst_n(reset_n),
        .o_ERROR(error), .o_work_state(state),
        .i_instr_mem_wr_vld(write_valid), .o_instr_mem_wr_rdy(write_ready),
        .i_instr_mem_wr_addr(write_address), .i_instr_mem_wr_data(write_data),
        .i_instr_mem_wr_finish(upload_done),
        .i_line_mem_rd_rdy(read_enable), .i_line_mem_rd_addr(read_address),
        .o_line_mem_rd_data(read_data),
        .i_scl(1'b1), .i_sda(1'b1), .o_sda(), .i_debug_ena(1'b0)
    );

    reg [7:0] image [0:262143];
    string image_path;
    integer byte_count, result_index;
    integer row, lane, cycles = 0, peak_operands = 0, peak_control = 0;
    reg [31:0] result, marker;
    reg [31:0] expected = 32'd120;
    reg custom_case, check_pc, check_opcode;
    integer target_pc;
    reg stacks_unbalanced;
    reg [7:0] target_opcode;
    integer target_hits = 0;
    reg saw_finish_fetch = 0;

    // Sample just before the final transition. This distinguishes the V1
    // fetch at byte zero after return from a guest trap during execution.
    always @(posedge clk)
        if (state == 2'b01 && dut.instr_finish && error === 0 &&
            dut.read_pointer == 0 && dut.Instr[7:0] === 0 &&
            dut.u_ctrl_unit.unreachable_instr)
            saw_finish_fetch <= 1;

    task automatic read_global(input integer index, output reg [31:0] value);
        begin
            @(negedge clk);
            read_enable = 1;
            read_address = 9'h100 + index;
            @(posedge clk);
            #1 value = read_data;
        end
    endtask

    initial begin
        if (!$value$plusargs("IMAGE=%s", image_path) ||
            !$value$plusargs("BYTES=%d", byte_count) ||
            !$value$plusargs("RESULT_GLOBAL=%d", result_index))
            $fatal(1, "Expected IMAGE, BYTES and RESULT_GLOBAL arguments");
        if (byte_count < 8 || byte_count > 262144 ||
            result_index < 0 || result_index + 1 >= `global_num_max)
            $fatal(1, "Invalid image size or result index");
        custom_case = $value$plusargs("EXPECTED=%h", expected);
        check_pc = $value$plusargs("CHECK_PC=%d", target_pc);
        check_opcode = $value$plusargs("CHECK_OPCODE=%h", target_opcode);
        if (check_pc != check_opcode)
            $fatal(1, "Supply CHECK_PC and CHECK_OPCODE together");
        $readmemh(image_path, image, 0, byte_count - 1);
        repeat (5) @(negedge clk);
        reset_n = 1;
        repeat (3) @(negedge clk);

        for (row = 0; row < (byte_count + 7) / 8; row = row + 1) begin
            if (write_ready !== 1'b1)
                $fatal(1, "Instruction memory rejected row %0d", row);
            write_valid = 1;
            write_address = row;
            write_data = 0;
            for (lane = 0; lane < 8 && row * 8 + lane < byte_count; lane = lane + 1)
                write_data[lane * 8 +: 8] = image[row * 8 + lane];
            @(negedge clk);
        end
        write_valid = 0;
        repeat (3) @(negedge clk); // Allow the controller to prefetch row zero.
        upload_done = 1;

        // Peak stack pointers are diagnostic. The assertions on the result and
        // completion marker both use the external data-memory interface.
        repeat (5000) begin
            @(posedge clk);
            #1;
            case (state)
                2'b01: begin
                    if (error !== 0)
                        $fatal(1, "Execution error %b at cycle %0d", error, cycles);
                    cycles = cycles + 1;
                    if (check_pc && dut.shift_vld && dut.read_pointer == target_pc &&
                        dut.Instr[7:0] === target_opcode)
                        target_hits = target_hits + 1;
                    if ($isunknown(dut.u_operand_stack.top_pointer) ||
                        $isunknown(dut.u_control_stack.top_pointer))
                        $fatal(1, "Unknown stack pointer");
                    if (dut.u_operand_stack.top_pointer > peak_operands)
                        peak_operands = dut.u_operand_stack.top_pointer;
                    if (dut.u_control_stack.top_pointer > peak_control)
                        peak_control = dut.u_control_stack.top_pointer;
                    if (peak_operands > `st_depth || peak_control > `call_stack_depth)
                        $fatal(1, "Stack capacity exceeded");
                end
                2'b11: begin
                    // On normal completion V1 decodes byte zero after the
                    // final return. Its post-finish error pins read 3'b100.
                    if (error !== 3'b100 || !saw_finish_fetch || cycles == 0)
                        $fatal(1, "Unexpected completion state, error=%b", error);
                    if (check_pc && target_hits != 1)
                        $fatal(1, "Expected one execution of opcode %02x at byte %0d, saw %0d",
                               target_opcode, target_pc, target_hits);
                    // Snapshot the stack state at finish, before the two public
                    // reads, so a failing call still reports its stored outputs.
                    stacks_unbalanced = dut.u_operand_stack.top_pointer !== 0 ||
                                        dut.u_control_stack.top_pointer !== 0 ||
                                        dut.u_control_stack.function_pointer_list_pointer !== 0;
                    read_global(result_index, result);
                    read_global(result_index + 1, marker);
                    if (stacks_unbalanced)
                        $fatal(1, "Unbalanced stacks at completion, got %08x %08x", result, marker);
                    if (result !== expected || marker !== 32'h5a17)
                        $fatal(1, "Expected result=%08x marker=00005a17, got %08x %08x", expected, result, marker);
                    if (custom_case)
                        $display("PASS %s  result=0x%08x marker=0x%08x", image_path, result, marker);
                    else $display("PASS %s  factorial(5)=%0d marker=0x%08x working_cycles=%0d operand_peak=%0d control_peak=%0d",
                             image_path, result, marker, cycles, peak_operands, peak_control);
                    $finish;
                end
                default: $fatal(1, "Unexpected work state %b", state);
            endcase
        end
        $fatal(1, "No completion within 5000 clock cycles");
    end
endmodule
