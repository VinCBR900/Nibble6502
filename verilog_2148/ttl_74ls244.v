// =============================================================================
// ttl_74ls244.v  --  synchronous model of one board IC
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
`ifndef TTL_74LS244_V
`define TTL_74LS244_V

// 74LS244  two 4-bit buffers.  In: /g1, a1, /g2, a2.  Out: y1, oe1, y2, oe2.
// Clobbers: nothing.
module ttl_74ls244(g1_n, a1, y1, oe1, g2_n, a2, y2, oe2);
  input g1_n, g2_n;
  input [3:0] a1, a2;
  output [3:0] y1, y2;
  output oe1, oe2;
  assign y1  = a1;
  assign oe1 = ~g1_n;
  assign y2  = a2;
  assign oe2 = ~g2_n;
endmodule

`endif
