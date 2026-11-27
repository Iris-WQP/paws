`timescale 1ns/1ps
// Simulation-only substitutes for absent process SRAM macros.
// Synchronous single-port read; nonblocking write; no read-during-write bypass.
// Zero initialization is an explicit bench assumption. EMA/EMAW/STOV/RET1N are
// accepted for port compatibility but have no electrical/timing behavior here.
module sram_sp_32768x8(
  output reg [7:0] Q, input CLK, CEN, GWEN,
  input [14:0] A, input [7:0] D,
  input STOV, input [2:0] EMA, input [1:0] EMAW, input EMAS, RET1N
);
  reg [7:0] mem [0:32767];
  integer i;
  initial begin Q=0; for(i=0;i<32768;i=i+1) mem[i]=0; end
  always @(posedge CLK) if (!CEN) begin
    if (!GWEN) mem[A] <= D; else Q <= mem[A];
  end
endmodule

module sram_sp_8192x32(
  output reg [31:0] Q, input CLK, CEN, GWEN,
  input [12:0] A, input [31:0] D,
  input STOV, input [2:0] EMA, input [1:0] EMAW, input EMAS, RET1N
);
  reg [31:0] mem [0:8191];
  integer i;
  initial begin Q=0; for(i=0;i<8192;i=i+1) mem[i]=0; end
  always @(posedge CLK) if (!CEN) begin
    if (!GWEN) mem[A] <= D; else Q <= mem[A];
  end
endmodule
