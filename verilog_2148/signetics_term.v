// =============================================================================
// signetics_term.v  --  32 column scrolling text screen
// Version : 3.0
// Copyright (c) 2026 Vincent Crabtree.  MIT License, see LICENSE.
// https://github.com/VinCBR900/Nibble6502
// Origin  : adapted from signetics_term in mango1.v,
//           https://github.com/VinCBR900/mango_one, a fork of
//           https://github.com/sehugg/mango_one by Steven Hugg (CC0 1.0).
//           The copyright above covers the changes.
// Usage   : `include from nibble6502.v after font_cp437_8x8.v.  Pulse te with a
//           character in ti: 10 = new line, 8 = rub out, 32 and up are shown,
//           others (including CR) are ignored.  New input is ignored for the 32
//           clocks a line takes to clear; serial characters are 4160 apart.
//           Adapted from mango_one (github.com/VinCBR900/mango_one): new line
//           is LF, and a line of exactly 32 characters gives one new line.
// History : 1.0  2026-12-30  First release.
//           1.1  2026-12-31  Copyright, licence and repository URL added.
//           3.0  2027-01-01  Copy for the 2148 board; comment only.
// =============================================================================
`ifndef SIGNETICS_TERM_H
`define SIGNETICS_TERM_H

// Module signetics_term.  In: clk, reset, hpos, vpos, te, ti.  Out: dot.
// Clobbers: the frame buffer, cursor and scroll position.
module signetics_term(clk, reset, hpos, vpos, te, ti, dot);
  input clk, reset, te;
  input [8:0] hpos, vpos;
  input [7:0] ti;
  output dot;

  reg [7:0] dshift[0:1023];       // 32 x 32 character buffer
  reg [9:0] dofs = 10'd896;       // write position: row 28 of the screen
  reg [9:0] scroll = 0;           // buffer position of the top left corner
  reg [5:0] scnt = 0;             // cells left to clear
  reg       wrapped = 0;          // column 31 was filled, already on new line

  always @(posedge clk)
    if (reset) begin
      dofs    <= 10'd896;
      scroll  <= 0;
      scnt    <= 0;
      wrapped <= 0;
    end else if (scnt != 0) begin
      dshift[scroll] <= 8'd0;
      scroll <= scroll + 10'd1;
      scnt   <= scnt - 6'd1;
    end else if (te) begin
      if (ti == 8'd10) begin
        if (!wrapped) begin
          scnt <= 6'd32;
          dofs <= (dofs + 10'd32) & ~10'd31;
        end
        wrapped <= 0;
      end else if (ti == 8'd8) begin
        if (dofs[4:0] != 0) begin
          dshift[dofs - 10'd1] <= 8'd32;
          dofs <= dofs - 10'd1;
        end
      end else if (ti >= 8'd32) begin
        dshift[dofs] <= ti;
        wrapped <= (dofs[4:0] == 5'd31);
        if (dofs[4:0] == 5'd31) scnt <= 6'd32;
        dofs <= dofs + 10'd1;
      end
    end

  wire [9:0] cell_addr = {vpos[7:3], hpos[7:3]} + scroll;
  wire [7:0] cur_char  = dshift[cell_addr];
  wire [7:0] char_data;
  font_cp437_8x8 tile_rom(.addr({cur_char, vpos[2:0]}), .data(char_data));
  assign dot = char_data[~hpos[2:0]];

  integer i;
  initial
    for (i = 0; i < 1024; i = i + 1) dshift[i] = 8'd0;
endmodule

`endif
