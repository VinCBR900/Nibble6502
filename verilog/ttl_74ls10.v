// =============================================================================
// ttl_74ls10.v  --  synchronous model of one board IC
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
`ifndef TTL_74LS10_V
`define TTL_74LS10_V

// 74LS10  triple 3-input NAND.  Gate 1: stretch.  Gate 2: /WE.
// In: a1..c1, a2..c2.  Out: y1, y2.  Clobbers: nothing.
module ttl_74ls10(a1, b1, c1, y1, a2, b2, c2, y2);
  input a1, b1, c1, a2, b2, c2;
  output y1, y2;
  assign y1 = ~(a1 & b1 & c1);
  assign y2 = ~(a2 & b2 & c2);
endmodule

`endif
