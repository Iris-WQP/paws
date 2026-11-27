`timescale 1ns/1ps

// Drive the decoded opcode and operand bus directly. Module loading, stacks,
// writeback and exceptions are outside this unit's boundary.
module integer_tb;
    reg clk = 0;
    always #5 clk = !clk;
    reg rst_n = 0;
    reg start = 0;
    reg [7:0] opcode = 0;
    reg [63:0] top, below;
    wire push, wide, float_select, result_valid;
    wire [3:0] pop;
    wire [4:0] operation;
    wire [1:0] source;
    wire [63:0] result;

    Decoder decode (
        .clk(clk), .rst_n(rst_n), .opcode(opcode),
        .function_content_start(1'b0), .code_content_running(1'b1),
        .push_num_out(push), .pop_num_out(pop), .push_select(source),
        .ALUControl(operation), .length_mode(wide), .alu_fpu_select(float_select)
    );
    ALU execute (
        .clk(clk), .rst_n(rst_n), .start(start), .A(top), .B(below),
        .C(64'b0), .ALUControl(operation), .length_mode(wide),
        .ALUResult(result), .result_vld(result_valid)
    );

    string vector_path;
    integer file, count, index, arity, cycles;
    reg multicycle;
    initial begin
        if (!$value$plusargs("vectors=%s", vector_path))
            $fatal(1, "Missing vector file");
        file = $fopen(vector_path, "r");
        if (!file) $fatal(1, "Cannot open vector file");
        repeat (2) @(negedge clk);
        rst_n = 1;
        index = 0;
        while (!$feof(file)) begin
            @(negedge clk);
            count = $fscanf(file, "%h %h %h %d\n", opcode, top, below, arity);
            if (count != 4) $fatal(1, "Malformed vector");
            #1;
            if (float_select !== 1'b0 || push !== 1'b1 ||
                pop !== arity[3:0] || source !== 2'b00)
                $fatal(1, "Invalid integer stack controls for %h", opcode);
            multicycle = (opcode >= 8'h6c && opcode <= 8'h70) ||
                         (opcode >= 8'h7e && opcode <= 8'h82);
            cycles = 0;
            if (multicycle) begin
                start = 1;
                @(negedge clk);
                start = 0;
                while (result_valid !== 1'b1 && cycles < 80) begin
                    @(negedge clk);
                    cycles = cycles + 1;
                end
                if (result_valid !== 1'b1) $fatal(1, "Timed out on %h", opcode);
            end
            $display("RESULT %0d %02h %016h %0d", index, opcode, result, cycles);
            index = index + 1;
        end
        $fclose(file);
        $finish;
    end
endmodule
