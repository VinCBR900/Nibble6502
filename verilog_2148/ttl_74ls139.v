// =============================================================================
// ttl_74ls139.v  --  synchronous model of one board IC
// Version : 3.0
// Copyright (c) 2026 Vincent Crabtree.  MIT License, see LICENSE.
// https://github.com/VinCBR900/Nibble6502
// Usage   : `include from board.v.  clk is the 4 MHz oscillator.
//           Registers change on the rising edge of clk.  Tri-state outputs are
//           data plus an output-enable.  Gate delays are not modelled (see
//           hardware_2148/sim for the timing simulation).
// History : 3.0  2027-01-01  First release.
// =============================================================================
`ifndef TTL_74LS139_V
`define TTL_74LS139_V

// 74LS139  two 2-to-4 decoders.  In: /g1, a1, b1, /g2, a2, b2.
// Out: /y1[3:0], /y2[3:0].  Clobbers: nothing.
module ttl_74ls139(g1_n, a1, b1, y1_n, g2_n, a2, b2, y2_n);
  input g1_n, a1, b1, g2_n, a2, b2;
  output [3:0] y1_n, y2_n;
  assign y1_n = g1_n ? 4'hF : ~(4'd1 << {b1, a1});
  assign y2_n = g2_n ? 4'hF : ~(4'd1 << {b2, a2});
endmodule

`endif
