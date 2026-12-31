// =============================================================================
// ram_2114.v  --  synchronous model of one board IC
// Version : 1.2
// Copyright (c) 2026 Vincent Crabtree.  MIT License, see LICENSE.
// https://github.com/VinCBR900/Nibble6502
// Usage   : `include from board.v.  clk is the 2 MHz oscillator.
//           Registers change on the rising edge of clk.  Tri-state outputs are
//           data plus an output-enable.  Gate delays are not modelled (see
//           hardware/sim for the timing simulation).
// History : 1.0  2026-12-30  First release (in chips.v), hardware 2.0.
//           1.1  2026-12-31  Copyright, licence and repository URL added.
//           1.2  2026-12-31  Moved from chips.v to its own file.
// =============================================================================
`ifndef RAM_2114_V
`define RAM_2114_V

// 2114  1K x 4 static RAM.  A write is taken at the end of a clock with /we
// low (the trailing edge of /WE).  In: clk, a, /we, din.  Out: dout.
// Clobbers: mem.
module ram_2114(clk, a, we_n, din, dout);
  input clk, we_n;
  input [9:0] a;
  input [3:0] din;
  output [3:0] dout;
  reg [3:0] mem[0:1023];
  always @(posedge clk)
    if (!we_n) mem[a] <= din;
  assign dout = mem[a];
endmodule

`endif
