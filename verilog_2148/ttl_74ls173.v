// =============================================================================
// ttl_74ls173.v  --  synchronous model of one board IC
// Version : 3.0
// Copyright (c) 2026 Vincent Crabtree.  MIT License, see LICENSE.
// https://github.com/VinCBR900/Nibble6502
// Usage   : `include from board.v.  clk is the 4 MHz oscillator.
//           Registers change on the rising edge of clk.  Tri-state outputs are
//           data plus an output-enable.  Gate delays are not modelled (see
//           hardware_2148/sim for the timing simulation).
// History : 1.0  2026-12-30  First release (in chips.v), hardware 2.0.
//           1.1  2026-12-31  Copyright, licence and repository URL added.
//           1.2  2026-12-31  Moved from chips.v to its own file.
//           3.0  2027-01-01  Copy for the 2148 / 6502A board (4 MHz clk).
// =============================================================================
`ifndef TTL_74LS173_V
`define TTL_74LS173_V

// 74LS173  4-bit register.  cke marks a clock whose end is a rising edge on
// the chip's CLK pin.  In: clk, cke, /g1, /g2 (data enables), /m, /n (output
// enables), d.  Out: q, oe.  Clobbers: its register.
module ttl_74ls173(clk, cke, g1_n, g2_n, m_n, n_n, d, q, oe);
  input clk, cke, g1_n, g2_n, m_n, n_n;
  input [3:0] d;
  output [3:0] q;
  output oe;
  reg [3:0] r = 0;
  always @(posedge clk)
    if (cke && !g1_n && !g2_n) r <= d;
  assign q  = r;
  assign oe = ~m_n & ~n_n;
endmodule

`endif
