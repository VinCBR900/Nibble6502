// =============================================================================
// ttl_74ls27.v  --  synchronous model of one board IC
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
`ifndef TTL_74LS27_V
`define TTL_74LS27_V

// 74LS27  triple 3-input NOR.  Gate 1 is the write decode; gates 2 and 3 only
// delay the flip-flop clock, so they have nothing to do here.
// In: a, b, c.  Out: y.  Clobbers: nothing.
module ttl_74ls27(a, b, c, y);
  input a, b, c;
  output y;
  assign y = ~(a | b | c);
endmodule

`endif
