`include "wasm_defines.vh"

// Reuse V1's loader, completion checks, public read port and timeout.
module tb_v1_corrected;
    tb_factorial bench();
    integer expected_returns, returns = 0, depth = 0;
    bit checking, expect_root, saw_root, reported, pause_requested, paused;
    reg [`instr_log2_bram_depth-1:0] continuation [0:`call_stack_depth-1];
    reg [`log_call_stack_depth:0] caller_frames [0:`call_stack_depth-1];
    initial begin
        checking = $value$plusargs("RETURN_COUNT=%d", expected_returns);
        expect_root = $test$plusargs("ROOT_RETURN");
        pause_requested = $test$plusargs("PAUSE_AT_RETURN");
    end

    // These fixtures encode every direct function index in one byte. Record the
    // PC after each call independently of the return address stored by the DUT.
    always @(posedge bench.clk) begin
        if (checking && bench.dut.shift_vld) begin
            if (bench.dut.function_call) begin
                if (depth >= `call_stack_depth) $fatal(1, "Reference call stack overflow");
                if (bench.dut.u_ctrl_unit.function_content_start)
                    continuation[depth] = 0;
                else begin
                    if (bench.dut.Instr[7:0] !== 8'h10 || bench.dut.Instr[15] !== 1'b0)
                        $fatal(1, "Unexpected call encoding in return fixture");
                    continuation[depth] = bench.dut.read_pointer + 2;
                end
                caller_frames[depth] = bench.dut.u_control_stack.top_pointer;
                depth = depth + 1;
            end else if (bench.dut.return_instr) begin
                if (depth == 0) $fatal(1, "Explicit return outside a function");
                depth = depth - 1;
                returns = returns + 1;
                saw_root = saw_root || depth == 0;
                #1; // Sample committed state before the next guest instruction.
                if (bench.dut.read_pointer !== continuation[depth] ||
                    bench.dut.u_control_stack.top_pointer !== caller_frames[depth] ||
                    bench.dut.u_control_stack.function_pointer_list_pointer !== depth)
                    $fatal(1, "Return failed to restore caller PC or frame depth");
                if (bench.dut.instr_finish !== (depth == 0))
                    $fatal(1, "Completion on wrong return (remaining calls=%0d)", depth);
            end else if (bench.dut.true_end && bench.dut.control_stack_top_type == 2'b01)
                depth = depth - 1;
        end
    end

    // The archived smoke bench ties debug-enable low. This directed test drives
    // that same input high for three edges while a live return waits to retire.
    initial begin : test_debug_hold
        reg [`instr_log2_bram_depth-1:0] pc;
        reg [`st_log2_depth:0] operands;
        reg [`log_call_stack_depth:0] frames;
        integer calls;
        if ($test$plusargs("PAUSE_AT_RETURN")) begin
            @(negedge bench.clk);
            while (!(bench.dut.shift_vld && bench.dut.return_instr))
                @(negedge bench.clk);
            pc = bench.dut.read_pointer;
            operands = bench.dut.u_operand_stack.top_pointer;
            frames = bench.dut.u_control_stack.top_pointer;
            calls = bench.dut.u_control_stack.function_pointer_list_pointer;
            force bench.dut.i_debug_ena = 1'b1;
            repeat (3) begin
                @(posedge bench.clk);
                #1;
                if (bench.state !== 2'b01 || bench.dut.shift_vld !== 0 ||
                    bench.dut.instr_finish !== 0 || bench.dut.read_pointer !== pc ||
                    bench.dut.u_operand_stack.top_pointer !== operands ||
                    bench.dut.u_control_stack.top_pointer !== frames ||
                    bench.dut.u_control_stack.function_pointer_list_pointer !== calls)
                    $fatal(1, "Return advanced during debug hold");
            end
            @(negedge bench.clk);
            release bench.dut.i_debug_ena;
            paused = 1;
        end
    end

    always @(negedge bench.clk) begin
        if (checking && bench.state == 2'b11 && !reported) begin
            if (returns != expected_returns || saw_root != expect_root ||
                depth != 0 || paused != pause_requested)
                $fatal(1, "Unexpected return count=%0d root=%b depth=%0d paused=%b",
                       returns, saw_root, depth, paused);
            $display("RETURN_CHECK count=%0d root=%0d paused=%0d", returns, saw_root, paused);
            reported = 1;
        end
    end
endmodule
