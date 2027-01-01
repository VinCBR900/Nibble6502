// =============================================================================
// nibble6502.v  --  the nibble6502 2148 / 6502A computer for 8bitworkshop
// Version : 3.0
// Copyright (c) 2026 Vincent Crabtree.  MIT License, see LICENSE.
// https://github.com/VinCBR900/Nibble6502
// Usage   : open this file in 8bitworkshop (platform "verilog").  clk runs the
//           board as its 4 MHz oscillator (so it simulates at half the speed
//           of the 2114 version).  Type at the screen: LI lists the
//           demo, RU runs it, ESC is Ctrl-C.  Letters are sent in capitals.
//           The ROM (rom_init.vh) is the same image as
//           firmware_2148/pbasic.bin.
// History : 1.0  2026-12-30  First release, hardware 2.0.
//           1.1  2026-12-31  Copyright, licence and repository URL added.
//           3.0  2027-01-01  2148 / 6502A board, 4 MHz clk.
// =============================================================================
`include "hvsync_generator.v"
`include "font_cp437_8x8.v"
`include "board.v"
`include "serial_bridge.v"
`include "signetics_term.v"

// Module nibble6502_top.  In: clk, reset, keycode.  Out: hsync, vsync, rgb,
// keystrobe.  Clobbers: all machine state.
module nibble6502_top(clk, reset, hsync, vsync, rgb, keycode, keystrobe);
  input clk, reset;
  input [7:0] keycode;
  output keystrobe;
  output hsync, vsync;
  output [2:0] rgb;

  wire rxd, txd, te, dot, display_on;
  wire [7:0] ti;
  wire [8:0] hpos, vpos;

  nibble_board board(.clk(clk), .reset(reset), .rxd(rxd), .txd(txd));

  serial_bridge bridge(.clk(clk), .reset(reset), .keycode(keycode),
                       .keystrobe(keystrobe), .rxd(rxd), .txd(txd),
                       .te(te), .ti(ti));

  hvsync_generator sync(.clk(clk), .reset(reset), .hsync(hsync),
                        .vsync(vsync), .display_on(display_on),
                        .hpos(hpos), .vpos(vpos));

  signetics_term screen(.clk(clk), .reset(reset), .hpos(hpos), .vpos(vpos),
                        .te(te), .ti(ti), .dot(dot));

  assign rgb = {1'b0, display_on & dot, 1'b0};   // green on black
endmodule
