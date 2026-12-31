// =============================================================================
// board.v  --  the nibble6502 board, wired chip for chip as the schematic
// Version : 1.2
// Copyright (c) 2026 Vincent Crabtree.  MIT License, see LICENSE.
// https://github.com/VinCBR900/Nibble6502
// Usage   : `include from nibble6502.v.  clk = 2 MHz (one tick = 500 ns).
//           rxd/txd are the J2 serial pins; 104 us per bit = 208 ticks.
//           The CPU is the synchronous Arlet core: it steps on the last tick
//           of each bus cycle and reads the data bus captured at that moment.
// History : 1.0  2026-12-30  First release, hardware 2.0.
//           1.1  2026-12-31  Copyright, licence and repository URL added.
//           1.2  2026-12-31  One `include per chip file, in place of chips.v.
// =============================================================================
`ifndef BOARD_H
`define BOARD_H
`include "cpu6502.v"
`include "ttl_74ls76a.v"
`include "ttl_74ls27.v"
`include "ttl_74ls10.v"
`include "ttl_74ls138.v"
`include "ttl_74ls257.v"
`include "ttl_74ls173.v"
`include "ttl_74ls244.v"
`include "ram_2114.v"
`include "rom_2716.v"

// Module nibble_board.  In: clk, reset, rxd.  Out: txd.  Clobbers: RAM.
module nibble_board(clk, reset, rxd, txd);
  input clk, reset, rxd;
  output txd;

  // ---- U1 CPU ---------------------------------------------------------------
  wire [15:0] A;
  wire [7:0]  DO;
  wire        WE;
  wire        RW = ~WE;
  wire [7:0]  D;                  // data bus
  reg  [7:0]  DIN;                // bus as read at the end of the last cycle

  wire PHI0, PHI0_N, NSEL, NSEL_N, HOLD_N, WP, WE_N;
  wire PHI2 = PHI0;
  wire cycle_end = PHI0 & HOLD_N; // PHI2 falls at the end of this tick

  cpu6502 U1(.clk(clk), .reset(reset), .AB(A), .DI(DIN), .DO(DO), .WE(WE),
             .IRQ(~rxd), .NMI(1'b0), .RDY(cycle_end));

  always @(posedge clk)
    if (cycle_end) DIN <= D;

  // ---- U7 address decode: C B A = A15 A14 R/W -------------------------------
  wire [7:0] Y_N;
  ttl_74ls138 U7(.a(RW), .b(A[14]), .c(A[15]), .g1(PHI2), .g2a_n(1'b0),
                 .g2b_n(1'b0), .y_n(Y_N));
  wire RDRAM_N = Y_N[1];
  wire IOWR_N  = Y_N[4];
  wire IORD_N  = Y_N[5];
  wire ROMOE_N = Y_N[7];

  // ---- U4, U5, U6 PHI0, nibble select, write stretch ------------------------
  ttl_74ls27 U5(.a(A[15]), .b(RW), .c(PHI0_N), .y(WP));
  // /WE's CLK2 inputs are tied high: the write happens at the end of the tick.
  ttl_74ls10 U6(.a1(WP), .b1(NSEL_N), .c1(WP), .y1(HOLD_N),
                .a2(WP), .b2(1'b1), .c2(1'b1), .y2(WE_N));
  ttl_74ls76a U4(.clk(clk),
                 .j1(HOLD_N), .k1(HOLD_N), .q1(PHI0), .q1_n(PHI0_N),
                 .j2(WP), .k2(1'b1), .pre2_n(RDRAM_N), .clr2_n(PHI0),
                 .q2(NSEL), .q2_n(NSEL_N));

  // ---- U3 RAM and U8 write multiplexer --------------------------------------
  wire [3:0] RD, WD;
  ttl_74ls257 U8(.sel(NSEL), .oe_n(WE_N), .a(D[3:0]), .b(D[7:4]), .y(WD));
  ram_2114 U3(.clk(clk), .a({A[9], A[7:0], NSEL}), .we_n(WE_N), .din(WD),
              .dout(RD));

  // ---- U11 low nibble latch, clocked by the rise of PHI2 --------------------
  wire [3:0] LOW;
  wire       low_oe;
  ttl_74ls173 U11(.clk(clk), .cke(~PHI0 & HOLD_N), .g1_n(1'b0), .g2_n(1'b0),
                  .m_n(RDRAM_N), .n_n(RDRAM_N), .d(RD), .q(LOW), .oe(low_oe));

  // ---- U10 high nibble buffer, and serial in on D7 --------------------------
  wire [3:0] HIGH, SER;
  wire       high_oe, ser_oe;
  ttl_74ls244 U10(.g1_n(RDRAM_N), .a1(RD), .y1(HIGH), .oe1(high_oe),
                  .g2_n(IORD_N), .a2({rxd, 3'b000}), .y2(SER), .oe2(ser_oe));

  // ---- U2 ROM ---------------------------------------------------------------
  wire [7:0] ROMD;
  wire       rom_oe;
  rom_2716 U2(.a(A[10:0]), .ce_n(1'b0), .oe_n(ROMOE_N), .d(ROMD),
              .oe_out(rom_oe));

  // ---- U9 serial transmit bit -----------------------------------------------
  wire [3:0] TXQ;
  wire       tx_oe;
  ttl_74ls173 U9(.clk(clk), .cke(1'b1), .g1_n(IOWR_N), .g2_n(1'b0),
                 .m_n(1'b0), .n_n(1'b0), .d({3'b000, D[0]}), .q(TXQ),
                 .oe(tx_oe));
  assign txd = TXQ[0];

  // ---- the data bus: undriven bits read as 1 --------------------------------
  assign D[3:0] = WE      ? DO[3:0]   :
                  low_oe  ? LOW       :
                  rom_oe  ? ROMD[3:0] : 4'hF;
  assign D[6:4] = WE      ? DO[6:4]   :
                  high_oe ? HIGH[2:0] :
                  rom_oe  ? ROMD[6:4] : 3'b111;
  assign D[7]   = WE      ? DO[7]     :
                  high_oe ? HIGH[3]   :
                  rom_oe  ? ROMD[7]   :
                  ser_oe  ? SER[3]    : 1'b1;
endmodule

`endif
