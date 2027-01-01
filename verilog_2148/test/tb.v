// =============================================================================
// tb.v  --  Icarus test bench for board.v: serial terminal on rxd/txd
// Version : 3.0
// Copyright (c) 2026 Vincent Crabtree.  MIT License, see LICENSE.
// https://github.com/VinCBR900/Nibble6502
// Usage   : run by test_board.py.  Plusargs:
//             +IN=file    bytes to type (default: none)
//             +TICKS=n    clocks to run (4 MHz)
//             +LOG=file   one "pc tick" line per instruction
//           TXD is written to out.txt.
// History : 1.0  2026-12-30  First release.
//           1.1  2026-12-31  Copyright, licence and repository URL added.
//           3.0  2027-01-01  2148 / 6502A board: 4 MHz clock, no serial port.
// =============================================================================
`timescale 1ns/1ns
`include "board.v"

// Module tb.  In: plusargs.  Out: out.txt, log, messages.  Clobbers: files.
module tb;
  localparam BIT  = 416;          // ticks per serial bit
  localparam GAP  = 20000;        // ticks between typed characters (5 ms)
  localparam EOL  = 400000;       // extra ticks after CR (100 ms)
  localparam BOOT = 400000;       // first character after 100 ms

  reg clk = 0, reset = 1, rxd = 1;
  wire txd;
  nibble_board B(clk, reset, rxd, txd);
  always #125 clk = ~clk;

  integer tick = 0, ticks = 2000000, contention = 0;
  integer fin = 0, fout, flog = 0;
  reg [8*256-1:0] name;

  // keyboard side: one 8N1 frame per input byte
  integer next_at = BOOT, txcnt = 0, nbits = 0, c;
  reg [9:0] sh = 10'h3FF;
  // terminal side
  integer rcnt = 0, rbit = -1;
  reg [7:0] rbyte;

  always @(posedge clk) begin
    tick <= tick + 1;
    // at most one driver on each half of the data bus
    if (!reset) begin
      if (B.WE + B.low_oe + B.rom_oe > 1) contention = contention + 1;
      if (B.WE + B.high_oe + B.rom_oe > 1) contention = contention + 1;
    end
    if (flog != 0 && !reset && B.cycle_end && B.U1.state == B.U1.DECODE)
      $fdisplay(flog, "%0d %0d", B.U1.PC - 16'd1, tick);

    if (nbits > 0) begin
      if (txcnt == BIT - 1) begin
        txcnt = 0;
        nbits = nbits - 1;
        sh = {1'b1, sh[9:1]};
      end else txcnt = txcnt + 1;
    end else if (fin != 0 && tick >= next_at) begin
      c = $fgetc(fin);
      if (c >= 0) begin
        sh = {1'b1, c[7:0], 1'b0};
        nbits = 10;
        txcnt = 0;
        next_at = tick + 10*BIT + GAP + (c == 13 ? EOL : 0);
      end else next_at = 32'h7FFFFFFF;
    end
    rxd <= nbits > 0 ? sh[0] : 1'b1;

    if (rbit < 0) begin
      if (!txd && !reset && tick > 2000) begin
        rbit = 0;
        rcnt = BIT + BIT/2 - 1;
      end
    end else if (rcnt > 0) rcnt = rcnt - 1;
    else begin
      if (rbit < 8) begin
        rbyte[rbit] = txd;
        rbit = rbit + 1;
        rcnt = BIT - 1;
      end else begin
        if (txd) $fwrite(fout, "%c", rbyte);
        else $display("framing error at tick %0d", tick);
        rbit = -1;
      end
    end

    if (tick == ticks) begin
      $display("contention %0d", contention);
      $fclose(fout);
      if (flog != 0) $fclose(flog);
      $finish;
    end
  end

  initial begin
    if ($value$plusargs("TICKS=%d", ticks)) ;
    if ($value$plusargs("IN=%s", name)) fin = $fopen(name, "rb");
    if ($value$plusargs("LOG=%s", name)) flog = $fopen(name, "w");
    fout = $fopen("out.txt", "wb");
    repeat (20) @(posedge clk);
    #100 reset = 0;
  end
endmodule
