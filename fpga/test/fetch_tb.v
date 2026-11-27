`timescale 1ns/1ps
// Probe the instruction-fetch and memory-enable logic at the controller's
// running-code boundary, bypassing the loader and the sequential datapath.
module fetch_tb;
    reg [87:0] instruction;
    wire data_load, data_store, running;
    wire [7:0] extra_bytes;
    wire [63:0] constant;
    integer opcode, load_count = 0, store_count = 0;

    CtrlUnit ctrl (
        .clk(1'b0), .rst_n(1'b1), .cu_working(1'b1),
        .read_pointer(18'd0), .Instr(instruction),
        .code_content_running(running), .store_en(data_store), .load_en(data_load),
        .read_pointer_shift_minusone(extra_bytes), .constant(constant)
    );

    task constant_probe(input [7:0] op, input [63:0] operand,
                        input integer observed_length, input [63:0] observed_constant);
        begin
            instruction = {16'd0, operand, op};
            #1;
            if ((extra_bytes + 1 !== observed_length) || constant !== observed_constant)
                $fatal(1, "Changed immediate path for %02h: bytes=%0d value=%h",
                       op, extra_bytes + 1, constant);
            $display("CONST %02h bytes=%0d value=%h", op, extra_bytes + 1, constant);
        end
    endtask

    initial begin
        force ctrl.instr_pointer_state = 2'b11;  // vector_content
        force ctrl.section_type = 8'h0a;        // code section
        force ctrl.code_pre_read_state = 2'b00; // function body
        for (opcode = 0; opcode < 256; opcode = opcode + 1) begin
            instruction = {80'd0, opcode[7:0]};
            #1;
            if (running !== 1'b1 ||
                data_load !== (opcode == 'h28 || opcode == 'h2a) ||
                data_store !== (opcode == 'h36 || opcode == 'h38))
                $fatal(1, "Changed memory controls for %02h", opcode[7:0]);
            load_count = load_count + data_load;
            store_count = store_count + data_store;
        end
        $display("Checked 256 opcode bytes: %0d load enables, %0d store enables",
                 load_count, store_count);
        // 0x70 is signed LEB128 for -16; floating immediates below encode 1.0.
        constant_probe(8'h41, 64'h70, 2, 64'hfffffffffffffff0);
        constant_probe(8'h42, 64'h70, 1, 64'hfffffffffffffff0);
        constant_probe(8'h43, 64'h3f800000, 2, 64'd0);
        constant_probe(8'h44, 64'h3ff0000000000000, 1, 64'd0);
        $finish;
    end
endmodule
