// `timescale 1ns / 1ps
`include "wasm_defines.vh"
module ALU_32bit(
input clk,
input rst_n,
input start,
input [31:0] A,
input [31:0] B,
input [31:0] C,
input [4:0] ALUControl,
output [31:0] ALUResult,
output busy,
output result_vld
);

localparam [4:0] OP_MUL   = 5'b10101;
localparam [4:0] OP_DIV_S = 5'b10110;
localparam [4:0] OP_DIV_U = 5'b10111;
localparam [4:0] OP_REM_S = 5'b11001;
localparam [4:0] OP_REM_U = 5'b11010;

localparam [1:0] ST_IDLE = 2'd0;
localparam [1:0] ST_MUL  = 2'd1;
localparam [1:0] ST_DIV  = 2'd2;

function [31:0] abs_u32;
    input [31:0] value;
    begin
        abs_u32 = value[31] ? (~value + 32'd1) : value;
    end
endfunction

wire multi_cycle_op = (ALUControl == OP_MUL) |
                      (ALUControl == OP_DIV_S) |
                      (ALUControl == OP_DIV_U) |
                      (ALUControl == OP_REM_S) |
                      (ALUControl == OP_REM_U);

reg [31:0] simple_result;
reg C_out;
reg [32:0] sum;
wire [31:0] eqz = {31'd0, (A == 32'd0)};
wire [31:0] eq = {31'd0, (A == B)};
wire [31:0] ne = {31'd0, ~(A == B)};
wire [31:0] lt_u = {31'd0, (B < A)};
wire [31:0] gt_u = {31'd0, (B > A)};
wire [31:0] lt_s = {31'd0, ($signed(B) < $signed(A))};
wire [31:0] gt_s = {31'd0, ($signed(B) > $signed(A))};
wire [1:0] popcnt_l0 [15:0];
wire [2:0] popcnt_l1 [7:0];
wire [3:0] popcnt_l2 [3:0];
wire [4:0] popcnt_l3 [1:0];
wire [5:0] popcnt_total;

genvar popcnt_idx;
generate
    for (popcnt_idx = 0; popcnt_idx < 16; popcnt_idx = popcnt_idx + 1) begin: gen_popcnt_l0
        assign popcnt_l0[popcnt_idx] = A[2*popcnt_idx] + A[2*popcnt_idx + 1];
    end
    for (popcnt_idx = 0; popcnt_idx < 8; popcnt_idx = popcnt_idx + 1) begin: gen_popcnt_l1
        assign popcnt_l1[popcnt_idx] = popcnt_l0[2*popcnt_idx] + popcnt_l0[2*popcnt_idx + 1];
    end
    for (popcnt_idx = 0; popcnt_idx < 4; popcnt_idx = popcnt_idx + 1) begin: gen_popcnt_l2
        assign popcnt_l2[popcnt_idx] = popcnt_l1[2*popcnt_idx] + popcnt_l1[2*popcnt_idx + 1];
    end
    for (popcnt_idx = 0; popcnt_idx < 2; popcnt_idx = popcnt_idx + 1) begin: gen_popcnt_l3
        assign popcnt_l3[popcnt_idx] = popcnt_l2[2*popcnt_idx] + popcnt_l2[2*popcnt_idx + 1];
    end
endgenerate

assign popcnt_total = popcnt_l3[0] + popcnt_l3[1];

reg [31:0] multi_result;
reg busy_r;
reg result_vld_r;
reg [1:0] state;
reg [5:0] iter_count;

reg [63:0] mul_accum;
reg [63:0] mul_multiplicand;
reg [31:0] mul_multiplier;

reg [31:0] div_dividend_shift;
reg [31:0] div_divisor_mag;
reg [31:0] div_quotient;
reg [32:0] div_remainder;
reg div_signed;
reg div_return_remainder;
reg div_neg_quotient;
reg div_neg_remainder;
reg [31:0] div_dividend_original;

reg [32:0] div_trial;
reg [32:0] div_next_remainder;
reg [31:0] div_next_quotient;
reg [31:0] signed_div_result;
reg [31:0] signed_rem_result;

assign busy = busy_r;
assign result_vld = result_vld_r;
assign ALUResult = multi_cycle_op ? multi_result : simple_result;

always @(*) begin
    {C_out, sum} = (ALUControl[0]) ? (B + (~A) + 1'b1) : (A + B);
    case (ALUControl)
        5'b00000, 5'b00001: simple_result = sum[31:0];
        5'b00010: simple_result = A & B;
        5'b00011: simple_result = A | B;
        5'b00100: simple_result = eqz[0] ? B : C;
        5'b00101: simple_result = eqz;
        5'b00110: simple_result = eq;
        5'b00111: simple_result = lt_u;
        5'b01000: simple_result = gt_u;
        5'b01001: simple_result = lt_u | eq;
        5'b01010: simple_result = gt_u | eq;
        5'b01011: simple_result = lt_s;
        5'b01100: simple_result = gt_s;
        5'b01101: simple_result = lt_s | eq;
        5'b01110: simple_result = gt_s | eq;
        5'b01111: simple_result = ne;
        5'b10000: simple_result = B << A[4:0];
        5'b10001: simple_result = $signed(B) >>> A[4:0];
        5'b10010: simple_result = B >> A[4:0];
        5'b10011: simple_result = (A[4:0] == 5'd0) ? B : ((B << A[4:0]) | (B >> (32 - A[4:0])));
        5'b10100: simple_result = (A[4:0] == 5'd0) ? B : ((B >> A[4:0]) | (B << (32 - A[4:0])));
        5'b11000: simple_result = A ^ B;
        5'b11011: simple_result = {26'd0, popcnt_total};
        default: simple_result = 32'd0;
    endcase
end

always @(posedge clk or negedge rst_n) begin
    if (~rst_n) begin
        multi_result <= 32'd0;
        busy_r <= 1'b0;
        result_vld_r <= 1'b0;
        state <= ST_IDLE;
        iter_count <= 6'd0;
        mul_accum <= 64'd0;
        mul_multiplicand <= 64'd0;
        mul_multiplier <= 32'd0;
        div_dividend_shift <= 32'd0;
        div_divisor_mag <= 32'd0;
        div_quotient <= 32'd0;
        div_remainder <= 33'd0;
        div_signed <= 1'b0;
        div_return_remainder <= 1'b0;
        div_neg_quotient <= 1'b0;
        div_neg_remainder <= 1'b0;
        div_dividend_original <= 32'd0;
    end else begin
        result_vld_r <= 1'b0;

        if (start && multi_cycle_op && (~busy_r)) begin
            case (ALUControl)
                OP_MUL: begin
                    busy_r <= 1'b1;
                    state <= ST_MUL;
                    iter_count <= 6'd32;
                    mul_accum <= 64'd0;
                    mul_multiplicand <= {32'd0, B};
                    mul_multiplier <= A;
                end
                OP_DIV_S, OP_DIV_U, OP_REM_S, OP_REM_U: begin
                    div_signed <= (ALUControl == OP_DIV_S) || (ALUControl == OP_REM_S);
                    div_return_remainder <= (ALUControl == OP_REM_S) || (ALUControl == OP_REM_U);
                    div_neg_quotient <= ((ALUControl == OP_DIV_S) || (ALUControl == OP_REM_S)) ? (A[31] ^ B[31]) : 1'b0;
                    div_neg_remainder <= ((ALUControl == OP_DIV_S) || (ALUControl == OP_REM_S)) ? B[31] : 1'b0;
                    div_dividend_original <= B;
                    div_dividend_shift <= ((ALUControl == OP_DIV_S) || (ALUControl == OP_REM_S)) ? abs_u32(B) : B;
                    div_divisor_mag <= ((ALUControl == OP_DIV_S) || (ALUControl == OP_REM_S)) ? abs_u32(A) : A;
                    div_quotient <= 32'd0;
                    div_remainder <= 33'd0;

                    if (A == 32'd0) begin
                        multi_result <= ((ALUControl == OP_REM_S) || (ALUControl == OP_REM_U)) ? B : 32'hFFFF_FFFF;
                        busy_r <= 1'b0;
                        state <= ST_IDLE;
                        iter_count <= 6'd0;
                        result_vld_r <= 1'b1;
                    end else if ((ALUControl == OP_DIV_S || ALUControl == OP_REM_S) &&
                                 (B == 32'h8000_0000) && (A == 32'hFFFF_FFFF)) begin
                        multi_result <= (ALUControl == OP_REM_S) ? 32'd0 : 32'h8000_0000;
                        busy_r <= 1'b0;
                        state <= ST_IDLE;
                        iter_count <= 6'd0;
                        result_vld_r <= 1'b1;
                    end else begin
                        busy_r <= 1'b1;
                        state <= ST_DIV;
                        iter_count <= 6'd32;
                    end
                end
                default: begin
                    busy_r <= 1'b0;
                    state <= ST_IDLE;
                end
            endcase
        end else if (busy_r) begin
            case (state)
                ST_MUL: begin
                    if (mul_multiplier[0]) begin
                        mul_accum <= mul_accum + mul_multiplicand;
                    end
                    mul_multiplicand <= mul_multiplicand << 1;
                    mul_multiplier <= mul_multiplier >> 1;
                    iter_count <= iter_count - 1'b1;

                    if (iter_count == 6'd1) begin
                        multi_result <= mul_multiplier[0] ? (mul_accum + mul_multiplicand) : mul_accum;
                        busy_r <= 1'b0;
                        state <= ST_IDLE;
                        result_vld_r <= 1'b1;
                    end
                end
                ST_DIV: begin
                    div_trial = {div_remainder[31:0], div_dividend_shift[31]};
                    if (div_trial >= {1'b0, div_divisor_mag}) begin
                        div_next_remainder = div_trial - {1'b0, div_divisor_mag};
                        div_next_quotient = {div_quotient[30:0], 1'b1};
                    end else begin
                        div_next_remainder = div_trial;
                        div_next_quotient = {div_quotient[30:0], 1'b0};
                    end

                    div_remainder <= div_next_remainder;
                    div_quotient <= div_next_quotient;
                    div_dividend_shift <= {div_dividend_shift[30:0], 1'b0};
                    iter_count <= iter_count - 1'b1;

                    if (iter_count == 6'd1) begin
                        if (div_signed) begin
                            signed_div_result = div_neg_quotient ? (~div_next_quotient + 32'd1) : div_next_quotient;
                            signed_rem_result = div_neg_remainder ? (~div_next_remainder[31:0] + 32'd1) : div_next_remainder[31:0];
                            multi_result <= div_return_remainder ? signed_rem_result : signed_div_result;
                        end else begin
                            multi_result <= div_return_remainder ? div_next_remainder[31:0] : div_next_quotient;
                        end
                        busy_r <= 1'b0;
                        state <= ST_IDLE;
                        result_vld_r <= 1'b1;
                    end
                end
                default: begin
                    busy_r <= 1'b0;
                    state <= ST_IDLE;
                end
            endcase
        end
    end
end

endmodule
