`timescale 1ns/1ps

module float_tb;
    reg clk = 0;
    always #5 clk = !clk;
    reg reset_n = 0;
    reg start = 0;
    reg [7:0] opcode = 0;
    reg [63:0] top = 0, below = 0;
    wire push, wide, float_select, valid;
    wire [3:0] pop;
    wire [4:0] operation;
    wire [1:0] source;
    wire [63:0] result;
    Decoder decode(
        .clk(clk), .rst_n(reset_n), .opcode(opcode),
        .code_content_running(1'b1), .function_content_start(1'b0),
        .push_num_out(push), .pop_num_out(pop), .push_select(source),
        .length_mode(wide), .ALUControl(operation), .alu_fpu_select(float_select)
    );
    FPU execute(
        .clk(clk), .rst_n(reset_n), .start(start), .A(top), .B(below),
        .ALUControl(operation), .length_mode(wide), .FPUResult(result), .result_vld(valid)
    );
    // WASM_TOP sends start and waits for valid for only these controls.
    wire multicycle = operation == 5'h00 || operation == 5'h01 ||
                      operation == 5'h15 || operation == 5'h16 || operation == 5'h13;
    integer fd, fields, index = 0, arity, expected_wide, clocks;
    string vector_path;
    initial begin
        if (!$value$plusargs("vectors=%s", vector_path)) $fatal(1, "Missing vector file");
        fd = $fopen(vector_path, "r");
        if (!fd) $fatal(1, "Cannot open vectors");
        while (!$feof(fd)) begin
            // Reset between independent inputs, including after a result-valid timeout.
            @(negedge clk);
            reset_n = 0;
            repeat (3) @(negedge clk);
            reset_n = 1;
            repeat (3) @(negedge clk);
            // A completed f64.sqrt(+infinity) seeds the public result bus, so
            // a stale value is distinguishable from a newly computed answer.
            opcode = 8'h9f;
            top = 64'h7ff0000000000000;
            below = 0;
            start = 1;
            @(negedge clk);
            if (!valid || result !== 64'h7ff0000000000000) $fatal(1, "Seed failed");
            start = 0;
            @(negedge clk);
            fields = $fscanf(fd, "%h %h %h %d %d\n", opcode, top, below, arity, expected_wide);
            if (fields != 5) $fatal(1, "Invalid vector");
            #1;
            if (float_select !== 1 || push !== 1 || pop !== arity[3:0] ||
                source !== 0 || wide !== expected_wide[0]) $fatal(1, "Invalid decoder controls for %02h", opcode);
            clocks = 0;
            if (multicycle) begin
                start = 1;
                @(negedge clk);
                start = 0;
                while (valid !== 1 && clocks < 512) begin
                    @(negedge clk);
                    clocks = clocks + 1;
                end
            end
            $display("FP %0d %02h %d %d %016h %016h", index, opcode, multicycle, valid, result, execute.simple_result);
            index = index + 1;
        end
        $fclose(fd);
        $finish;
    end
endmodule
