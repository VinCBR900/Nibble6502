// =============================================================================
// ttl_74ls257.v  --  synchronous model of one board IC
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
`ifndef TTL_74LS257_V
`define TTL_74LS257_V

// 74LS257  quad 2-input multiplexer.  In: sel, /oe, a, b.  Out: y (all ones
// when disabled).  Clobbers: nothing.
module ttl_74ls257(sel, oe_n, a, b, y);
  input sel, oe_n;
  input [3:0] a, b;
  output [3:0] y;
  assign y = oe_n ? 4'hF : sel ? b : a;
endmodule

`endif
