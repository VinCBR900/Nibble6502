// =============================================================================
// ram_2148.v  --  synchronous model of one board IC
// Version : 3.0
// Copyright (c) 2026 Vincent Crabtree.  MIT License, see LICENSE.
// https://github.com/VinCBR900/Nibble6502
// Usage   : `include from board.v.  clk is the 4 MHz oscillator.
//           Registers change on the rising edge of clk.  Tri-state outputs are
//           data plus an output-enable.  Gate delays are not modelled (see
//           hardware_2148/sim for the timing simulation).
// History : 3.0  2027-01-01  First release.
// =============================================================================
`ifndef RAM_2148_V
`define RAM_2148_V

// 2148  1K x 4 static RAM.  A write is taken at the end of a clock with /cs
// and /we low (the trailing edge of the /WE pulse).  In: clk, a, /cs, /we,
// din.  Out: dout (all ones unless reading).  Clobbers: mem.
module ram_2148(clk, a, cs_n, we_n, din, dout);
  input clk, cs_n, we_n;
  input [9:0] a;
  input [3:0] din;
  output [3:0] dout;
  reg [3:0] mem[0:1023];
  always @(posedge clk)
    if (!cs_n && !we_n) mem[a] <= din;
  assign dout = (!cs_n && we_n) ? mem[a] : 4'hF;
endmodule

`endif
