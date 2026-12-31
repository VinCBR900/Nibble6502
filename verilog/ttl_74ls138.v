// =============================================================================
// ttl_74ls138.v  --  synchronous model of one board IC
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
`ifndef TTL_74LS138_V
`define TTL_74LS138_V

// 74LS138  3-to-8 decoder.  In: c,b,a, g1, /g2a, /g2b.  Out: /y[7:0].
// Clobbers: nothing.
module ttl_74ls138(a, b, c, g1, g2a_n, g2b_n, y_n);
  input a, b, c, g1, g2a_n, g2b_n;
  output [7:0] y_n;
  assign y_n = (g1 & ~g2a_n & ~g2b_n) ? ~(8'd1 << {c, b, a}) : 8'hFF;
endmodule

`endif
