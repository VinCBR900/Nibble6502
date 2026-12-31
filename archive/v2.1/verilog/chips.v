// =============================================================================
// chips.v  --  synchronous models of the board's ICs, one module per part
// Version : 1.1
// Copyright (c) 2026 Vincent Crabtree.  MIT License, see LICENSE.
// https://github.com/VinCBR900/Nibble6502
// Usage   : `include from board.v.  clk is the 2 MHz oscillator; every
//           register changes on its rising edge.  Tri-state outputs are given
//           as data plus an output-enable.  Gate delays are not modelled (see
//           hardware/sim for the timing simulation).
// History : 1.0  2026-12-30  First release, hardware 2.0.
//           1.1  2026-12-31  Copyright, licence and repository URL added.
// =============================================================================
`ifndef CHIPS_H
`define CHIPS_H

// 74LS76A  dual JK.  FF1: PHI0.  FF2: nibble select, with preset and clear.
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

// 74LS27  triple 3-input NOR.  Gate 1 is the write decode; gates 2 and 3 only
// delay the flip-flop clock, so they have nothing to do here.
// In: a, b, c.  Out: y.  Clobbers: nothing.
module ttl_74ls27(a, b, c, y);
  input a, b, c;
  output y;
  assign y = ~(a | b | c);
endmodule

// 74LS10  triple 3-input NAND.  Gate 1: stretch.  Gate 2: /WE.
// In: a1..c1, a2..c2.  Out: y1, y2.  Clobbers: nothing.
module ttl_74ls10(a1, b1, c1, y1, a2, b2, c2, y2);
  input a1, b1, c1, a2, b2, c2;
  output y1, y2;
  assign y1 = ~(a1 & b1 & c1);
  assign y2 = ~(a2 & b2 & c2);
endmodule

// 74LS138  3-to-8 decoder.  In: c,b,a, g1, /g2a, /g2b.  Out: /y[7:0].
// Clobbers: nothing.
module ttl_74ls138(a, b, c, g1, g2a_n, g2b_n, y_n);
  input a, b, c, g1, g2a_n, g2b_n;
  output [7:0] y_n;
  assign y_n = (g1 & ~g2a_n & ~g2b_n) ? ~(8'd1 << {c, b, a}) : 8'hFF;
endmodule

// 74LS257  quad 2-input multiplexer.  In: sel, /oe, a, b.  Out: y (all ones
// when disabled).  Clobbers: nothing.
module ttl_74ls257(sel, oe_n, a, b, y);
  input sel, oe_n;
  input [3:0] a, b;
  output [3:0] y;
  assign y = oe_n ? 4'hF : sel ? b : a;
endmodule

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

// 2716  2K x 8 EPROM, contents from rom_init.vh.  In: a, /ce, /oe.
// Out: d, oe_out.  Clobbers: nothing.
module rom_2716(a, ce_n, oe_n, d, oe_out);
  input [10:0] a;
  input ce_n, oe_n;
  output [7:0] d;
  output oe_out;
  reg [7:0] rom[0:2047];
  assign d = rom[a];
  assign oe_out = ~ce_n & ~oe_n;
`include "rom_init.vh"
endmodule

`endif
