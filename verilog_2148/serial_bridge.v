// =============================================================================
// serial_bridge.v  --  8bitworkshop keyboard and screen to the serial pins
// Version : 3.0
// Copyright (c) 2026 Vincent Crabtree.  MIT License, see LICENSE.
// https://github.com/VinCBR900/Nibble6502
// Usage   : `include from nibble6502.v.  Plays the part of the terminal on J2:
//           each key becomes a 9600 8N1 frame on rxd (ESC sends Ctrl-C), and
//           frames on txd are decoded and passed to the screen.
//           clk = 4 MHz, so one bit is 416 clocks.
// History : 1.0  2026-12-30  First release.
//           1.1  2026-12-31  Copyright, licence and repository URL added.
//           3.0  2027-01-01  4 MHz clock for the 2148 / 6502A board.
// =============================================================================
`ifndef SERIAL_BRIDGE_H
`define SERIAL_BRIDGE_H

// Module serial_bridge.  In: clk, reset, keycode (bit 7 = key waiting), txd.
// Out: keystrobe (key taken), rxd, te (one clock per received byte), ti.
// Clobbers: its own shift registers and counters.
module serial_bridge(clk, reset, keycode, keystrobe, rxd, txd, te, ti);
  input clk, reset, txd;
  input [7:0] keycode;
  output reg keystrobe;
  output rxd;
  output reg te;
  output reg [7:0] ti;

  localparam [9:0] BIT = 10'd416;           // 104 us
  localparam [9:0] ONE_AND_HALF = 10'd624;  // start edge to middle of bit 0

  // ---- keyboard to rxd ------------------------------------------------------
  reg [9:0] sh = 10'h3FF;
  reg [3:0] nbits = 0;
  reg [9:0] txcnt = 0;
  wire [6:0] key = keycode[6:0];
  wire [7:0] ascii = (key == 7'd27) ? 8'h03 : {1'b0, key};   // ESC = Ctrl-C
  assign rxd = (nbits != 0) ? sh[0] : 1'b1;

  always @(posedge clk) begin
    keystrobe <= 0;
    if (reset) nbits <= 0;
    else if (nbits != 0) begin
      if (txcnt == BIT - 10'd1) begin
        txcnt <= 0;
        sh    <= {1'b1, sh[9:1]};
        nbits <= nbits - 4'd1;
      end else txcnt <= txcnt + 10'd1;
    end else if (keycode[7] && !keystrobe) begin
      keystrobe <= 1;
      sh    <= {1'b1, ascii, 1'b0};
      nbits <= 4'd10;
      txcnt <= 0;
    end
  end

  // ---- txd to screen --------------------------------------------------------
  reg       armed = 0;                      // txd has been idle high
  reg       busy = 0;
  reg [9:0] rcnt = 0;
  reg [3:0] rbit = 0;
  reg [7:0] rbyte = 0;

  always @(posedge clk) begin
    te <= 0;
    if (reset) begin
      busy  <= 0;
      armed <= 0;
    end else if (!busy) begin
      if (txd) armed <= 1;
      else if (armed) begin                 // start bit
        busy <= 1;
        rbit <= 0;
        rcnt <= ONE_AND_HALF - 10'd1;
      end
    end else if (rcnt != 0) rcnt <= rcnt - 10'd1;
    else if (rbit != 4'd8) begin
      rbyte <= {txd, rbyte[7:1]};
      rbit  <= rbit + 4'd1;
      rcnt  <= BIT - 10'd1;
    end else begin                          // middle of the stop bit
      busy  <= 0;
      armed <= txd;
      if (txd) begin
        te <= 1;
        ti <= rbyte;
      end
    end
  end
endmodule

`endif
