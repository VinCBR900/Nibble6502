// =============================================================================
// ttl_74ls76a.v  --  synchronous model of one board IC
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
`ifndef TTL_74LS76A_V
`define TTL_74LS76A_V

// 74LS76A  dual JK.  FF1: PHI0, 1 MHz.  FF2: the same a quarter cycle later
// (RAM address bit A0).
// In: clk, J/K, /PRE2, /CLR2.  Out: Q, /Q.  Clobbers: its two flip-flops.
module ttl_74ls76a(clk, j1, k1, q1, q1_n, j2, k2, pre2_n, clr2_n, q2, q2_n);
  input clk, j1, k1, j2, k2, pre2_n, clr2_n;
  output q1, q1_n, q2, q2_n;
  reg ff1 = 0, ff2 = 0;
  always @(posedge clk) begin
    ff1 <= (j1 & ~ff1) | (~k1 & ff1);
    ff2 <= !clr2_n ? 1'b0 : !pre2_n ? 1'b1 : (j2 & ~ff2) | (~k2 & ff2);
  end
  assign q1   = ff1;
  assign q1_n = ~ff1;
  assign q2   = !clr2_n ? 1'b0 : !pre2_n ? 1'b1 : ff2;
  assign q2_n = ~q2;
endmodule

`endif
