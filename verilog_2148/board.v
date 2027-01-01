// =============================================================================
// board.v  --  the nibble6502 2148 / 6502A board, chip for chip
// Version : 3.0
// Copyright (c) 2026 Vincent Crabtree.  MIT License, see LICENSE.
// https://github.com/VinCBR900/Nibble6502
// Usage   : `include from nibble6502.v.  clk = 4 MHz (one tick = 250 ns, four
//           per CPU cycle).  rxd/txd are the J2 serial pins; 104 us per bit =
//           416 ticks.  rxd is the CPU's /IRQ and nothing else; txd is address
//           line A13 after the RC filter.
//           The CPU is the synchronous Arlet core: it steps on the last tick
//           of each bus cycle and reads the data bus captured at that moment.
//           Its CLI takes effect at once, a real NMOS 6502's one instruction
//           late; the serial driver works either way.
//           Not modelled: gate delays, and the U10 buffers that delay RAM
//           address bit A0 (hardware_2148/sim covers both).  PHI1 is just not PHI0.
// History : 3.0  2027-01-01  First release.
// =============================================================================
`ifndef BOARD_H
`define BOARD_H
`include "cpu6502.v"
`include "ttl_74ls76a.v"
`include "ttl_74ls139.v"
`include "ttl_74ls257.v"
`include "ttl_74ls173.v"
`include "ttl_74ls244.v"
`include "ram_2148.v"
`include "rom_2716.v"
`include "rc_filter.v"

// Module nibble_board.  In: clk, reset, rxd.  Out: txd.  Clobbers: RAM.
module nibble_board(clk, reset, rxd, txd);
  input clk, reset, rxd;
  output txd;

  // ---- U1 CPU (6502A) -------------------------------------------------------
  wire [15:0] A;
  wire [7:0]  DO;
  wire        WE;
  wire        RW = ~WE;
  wire [7:0]  D;                  // data bus
  reg  [7:0]  DIN;                // bus as read at the end of the last cycle

  wire PHI0, PHI0_N, QUAD, QUAD_N;
  wire PHI1 = PHI0_N;             // the CPU's clock outputs
  wire PHI2 = PHI0;
  wire cycle_end = PHI2 & QUAD;   // PHI2 falls at the end of this tick

  cpu6502 U1(.clk(clk), .reset(reset), .AB(A), .DI(DIN), .DO(DO), .WE(WE),
             .IRQ(~rxd), .NMI(1'b0), .RDY(cycle_end));

  always @(posedge clk)
    if (cycle_end) DIN <= D;

  // ---- U4 clock: a two-bit Johnson counter on 4 MHz -------------------------
  // PHI0 QUAD steps 00, 10, 11, 01, one step per tick.
  ttl_74ls76a U4(.clk(clk),
                 .j1(QUAD_N), .k1(QUAD), .q1(PHI0), .q1_n(PHI0_N),
                 .j2(PHI0), .k2(PHI0_N), .pre2_n(1'b1), .clr2_n(1'b1),
                 .q2(QUAD), .q2_n(QUAD_N));

  // In the circuit NSEL is QUAD after four U10 buffers, so that it changes
  // after the first /WE pulse has ended.
  wire NSEL = QUAD;

  // ---- U7 address decode and write pulse ------------------------------------
  // First half:  reads, while PHI1 is low:   B A = A15, R/W.
  // Second half: writes: B A = PHI0, CLK4.  CLK4 high is the second half of a
  // tick and the write is taken at the end of the tick, so A is tied to 1.
  wire [3:0] Y1_N, Y2_N;
  ttl_74ls139 U7(.g1_n(PHI1), .a1(RW), .b1(A[15]), .y1_n(Y1_N),
                 .g2_n(RW), .a2(1'b1), .b2(PHI0), .y2_n(Y2_N));
  wire RDRAM_N = Y1_N[1];         // A15 = 0, read
  wire ROMOE_N = Y1_N[3];         // A15 = 1, read
  wire WE_N    = Y2_N[3];         // write pulse

  // ---- U3 RAM and U8 write multiplexer --------------------------------------
  wire [3:0] RD, WD;
  ttl_74ls257 U8(.sel(NSEL), .oe_n(WE_N), .a(D[3:0]), .b(D[7:4]), .y(WD));
  ram_2148 U3(.clk(clk), .a({A[9], A[7:0], NSEL}), .cs_n(A[15]),
              .we_n(WE_N), .din(WD), .dout(RD));

  // ---- U11 low nibble latch, clocked by the rise of NSEL --------------------
  wire [3:0] LOW;
  wire       low_oe;
  ttl_74ls173 U11(.clk(clk), .cke(PHI0 & ~QUAD), .g1_n(1'b0), .g2_n(1'b0),
                  .m_n(RDRAM_N), .n_n(RDRAM_N), .d(RD), .q(LOW), .oe(low_oe));

  // ---- U10 high nibble buffer; its other half is the A0 delay ---------------
  wire [3:0] HIGH, DLY;
  wire       high_oe, dly_oe;
  ttl_74ls244 U10(.g1_n(RDRAM_N), .a1(RD), .y1(HIGH), .oe1(high_oe),
                  .g2_n(1'b0), .a2({3'b000, QUAD}), .y2(DLY), .oe2(dly_oe));

  // ---- U2 ROM ---------------------------------------------------------------
  wire [7:0] ROMD;
  wire       rom_oe;
  rom_2716 U2(.a(A[10:0]), .ce_n(1'b0), .oe_n(ROMOE_N), .d(ROMD),
              .oe_out(rom_oe));

  // ---- serial transmit: address line A13 through R and C --------------------
  rc_filter RC1(.clk(clk), .reset(reset), .in(A[13]), .out(txd));

  // ---- the data bus: undriven bits read as 1 --------------------------------
  assign D[3:0] = WE      ? DO[3:0]   :
                  low_oe  ? LOW       :
                  rom_oe  ? ROMD[3:0] : 4'hF;
  assign D[7:4] = WE      ? DO[7:4]   :
                  high_oe ? HIGH      :
                  rom_oe  ? ROMD[7:4] : 4'hF;
endmodule

`endif
