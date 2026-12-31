// File    : models.v
// Version : 2.1
// Copyright (c) 2026 Vincent Crabtree.  MIT License, see LICENSE.
// https://github.com/VinCBR900/Nibble6502
// Purpose : Delay-annotated models of the parts in design.py, ports named by
//           package pin number, plus a 6502 bus-functional model.
// Usage   : compiled by sim.py with the generated top.v.  Plusargs:
//             +TTL=0|1|2|3     TTL delays typ, max, min(typ/MINDIV), random
//             +TADS=n          6502 address/RW valid after phi2 fall (ns)
//             +TMDS=n          6502 write data valid after phi2 rise (ns)
//             +SKEW=n          6502 phi0-in to phi2-out delay (ns)
//             +RISE=n          extra phi2 rising-edge delay (ns)
//             +TA=n            2114 speed grade, 150/200/300/450
//             +DUTY=n          oscillator high time, percent
//             +CYCLES=n        CPU bus cycles to run
//             +MINDIV=n        minimum TTL delay = typ/n (default 3)
// History : 1.0  2026-12-28  First release.
//           1.1  2026-12-29  Setup/hold checked at the real phi2 fall;
//                            floating bus holds by capacitance for tHR;
//                            +RISE; whole RAM array verified at end.
//           1.2  2026-12-29  Gate and latch outputs keep event order; RAM/ROM
//                            access timers cannot complete early; LS173
//                            setup/hold breach captures x; margins reported.
//           2.0  2026-12-30  Models for design 2.0 (LS27, LS76A, LS138,
//                            LS257); unused parts removed.  CPU model adds
//                            serial port reads and writes, ignores A8 in
//                            RAM, and checks the length of every bus cycle.
//                            200 ns RAM figures are the 2114AL-4 data sheet
//                            values (tW, tDW 120, tWR 0, tOTW 50).
//           2.1  2026-12-31  Copyright, licence and repository URL added.
`timescale 1ns/1ps

// Module cfg.  In: plusargs.  Out: settings, counters and margins, shared.
// Clobbers: nothing.
module cfg;
  integer ttl=1, tads=300, tmds=200, skew=30, rise=10, ta=150, cycles=4000;
  integer mindiv=3;
  integer errors=0;
  // worst observed: RAM data to U11 clock, tDW, tW, /WE rise to address change
  integer mrd=9999, mdw=9999, mtw=9999, mwr=9999;
  initial begin
    if ($value$plusargs("TTL=%d", ttl)) ;
    if ($value$plusargs("TADS=%d", tads)) ;
    if ($value$plusargs("TMDS=%d", tmds)) ;
    if ($value$plusargs("SKEW=%d", skew)) ;
    if ($value$plusargs("RISE=%d", rise)) ;
    if ($value$plusargs("TA=%d", ta)) ;
    if ($value$plusargs("CYCLES=%d", cycles)) ;
    if ($value$plusargs("MINDIV=%d", mindiv)) ;
  end
  // Task: keep output events in order. In: n (delay), tl (last event time).
  // Out: n, tl adjusted. Clobbers: nothing else.
  task ord(inout integer n, inout time tl);
    begin
      if ($time + n < tl) n = tl - $time;
      tl = $time + n;
    end
  endtask
  // Function: pick a delay. In: typ,max (ns). Out: delay. Clobbers: seed.
  function integer d(input integer typ, input integer mx);
    case (ttl)
      0: d = typ;
      1: d = mx;
      2: d = typ/mindiv;
      default: d = typ/mindiv + ($urandom % (mx - typ/mindiv + 1));
    endcase
  endfunction
endmodule

// Gate primitives.  Output events are kept in input order (a short delay may
// not overtake an earlier long one), otherwise a stale value could stick.
// Module nand3 (74LS10, 10/15 ns).  In: a,b,c.  Out: y.  Clobbers: nothing.
module nand3(input a, input b, input c, output reg y);
  time tl = 0; integer n;
  always @(a or b or c) begin
    n = cfg.d(10,15); cfg.ord(n, tl); y <= #(n) ~(a & b & c);
  end
endmodule
// Module nor3 (74LS27, 10/15 ns).  In: a,b,c.  Out: y.  Clobbers: nothing.
module nor3(input a, input b, input c, output reg y);
  time tl = 0; integer n;
  always @(a or b or c) begin
    n = cfg.d(10,15); cfg.ord(n, tl); y <= #(n) ~(a | b | c);
  end
endmodule

// Module ls10: triple 3-input NAND
// In: p1-5,9-11,13.  Out: p6,8,12.  Clobbers: nothing.
module ls10(input p1, input p2, input p13, output p12, input p3, input p4,
            input p5, output p6, input p9, input p10, input p11, output p8,
            input p7, input p14);
  nand3 a(p1,p2,p13,p12), b(p3,p4,p5,p6), c(p9,p10,p11,p8);
endmodule

// Module ls27: triple 3-input NOR
// In: p1-5,9-11,13.  Out: p6,8,12.  Clobbers: nothing.
module ls27(input p1, input p2, input p13, output p12, input p3, input p4,
            input p5, output p6, input p9, input p10, input p11, output p8,
            input p7, input p14);
  nor3 g1(p1,p2,p13,p12), g2(p3,p4,p5,p6), g3(p9,p10,p11,p8);
endmodule

// one JK flip-flop, negative edge, async clear/preset (74LS76A, 15/20 ns,
// setup 20 ns, hold 0).
// Module jk76.  In: clr_n,pre_n,ck,j,k.  Out: q,qn.  Clobbers: cfg.errors.
module jk76(input clr_n, input pre_n, input ck, input j, input k,
            output reg q, output reg qn);
  time tj = 0, tq = 0, tn = 0; integer n;
  reg sq = 0;                              // stored state
  initial begin q = 0; qn = 1; end
  // Task: schedule the outputs. In: a (q), b (qn). Clobbers: tq, tn.
  task drive(input a, input b);
    begin
      n = cfg.d(15,20); cfg.ord(n, tq); q <= #(n) a;
      n = cfg.d(15,20); cfg.ord(n, tn); qn <= #(n) b;
    end
  endtask
  always @(j or k) tj = $time;
  always @(negedge ck) if (clr_n === 1 && pre_n === 1) begin
    if ($time > 3000 && $time - tj < 20) begin
      cfg.errors = cfg.errors + 1; $display("ERR JK setup at %0t", $time);
    end
    case ({j,k})
      2'b01: sq = 0;
      2'b10: sq = 1;
      2'b11: sq = ~sq;
      default: ;
    endcase
    drive(sq, ~sq);
  end
  always @(clr_n or pre_n) begin
    if (clr_n === 0 && pre_n === 0) begin sq = 1'bx; drive(1'b1, 1'b1); end
    else if (clr_n === 0) begin sq = 0; drive(1'b0, 1'b1); end
    else if (pre_n === 0) begin sq = 1; drive(1'b1, 1'b0); end
    else if (sq === 1'bx) begin
      cfg.errors = cfg.errors + 1;
      $display("ERR JK preset and clear released together at %0t", $time);
      sq = 0;
    end
  end
endmodule

// Module ls76: dual JK.  In: p1-4,6-9,12,16.  Out: p10,11,14,15.
// Clobbers: nothing.
module ls76(input p1, input p2, input p3, input p4, input p5, input p6,
            input p7, input p8, input p9, output p10, output p11, input p12,
            input p13, output p14, output p15, input p16);
  jk76 a(.clr_n(p3), .pre_n(p2), .ck(p1), .j(p4), .k(p16), .q(p15), .qn(p14));
  jk76 b(.clr_n(p8), .pre_n(p7), .ck(p6), .j(p9), .k(p12), .q(p11), .qn(p10));
endmodule

// one output of a 74LS138: falls in 27/41 ns, rises in 18/27 ns (worst of the
// select and enable paths in the data sheet)
// Module dec1.  In: en, s, k.  Out: y.  Clobbers: nothing.
module dec1(input en, input [2:0] s, input [2:0] k, output reg y);
  time tl = 0; integer n; wire want = ~(en && (s == k));
  initial y = 1;
  always @(want) begin
    n = (want === 1'b0) ? cfg.d(27,41) : cfg.d(18,27);
    cfg.ord(n, tl); y <= #(n) want;
  end
endmodule

// Module ls138: 3-to-8 decoder.  In: p1-3 (A,B,C), p4,5 (/G2), p6 (G1).
// Out: p7,9-15.  Clobbers: nothing.
module ls138(input p1, input p2, input p3, input p4, input p5, input p6,
             output p7, input p8, output p9, output p10, output p11,
             output p12, output p13, output p14, output p15, input p16);
  wire en = p6 && !p4 && !p5; wire [2:0] s = {p3,p2,p1};
  dec1 y0(en,s,3'd0,p15), y1(en,s,3'd1,p14), y2(en,s,3'd2,p13),
       y3(en,s,3'd3,p12), y4(en,s,3'd4,p11), y5(en,s,3'd5,p10),
       y6(en,s,3'd6,p9),  y7(en,s,3'd7,p7);
endmodule

// Module ls257: quad 2-to-1 multiplexer, 3-state (LS257B: data 12/15, select
// 14/21, enable 20/25, disable 18/25 ns).
// In: p1 S, p15 /OE, I0/I1 pins.  Out: p4,7,9,12.  Clobbers: nothing.
module ls257(input p1, input p2, input p3, output p4, input p5, input p6,
             output p7, input p8, output p9, input p10, input p11,
             output p12, input p13, input p14, input p15, input p16);
  reg en = 0, s; reg [3:0] a, b;
  time ts = 0, ta_ = 0, tb = 0, te = 0; integer n;
  always @(p1) begin n = cfg.d(14,21); cfg.ord(n, ts); s <= #(n) p1; end
  always @(p2 or p5 or p11 or p14) begin
    n = cfg.d(12,15); cfg.ord(n, ta_); a <= #(n) {p14,p11,p5,p2};
  end
  always @(p3 or p6 or p10 or p13) begin
    n = cfg.d(12,15); cfg.ord(n, tb); b <= #(n) {p13,p10,p6,p3};
  end
  always @(p15) begin
    n = p15 ? cfg.d(18,25) : cfg.d(20,25); cfg.ord(n, te); en <= #(n) ~p15;
  end
  assign {p12,p9,p7,p4} = en ? (s ? b : a) : 4'bz;
endmodule

// Module ls173: 4-bit 3-state register
// In: D, p7 clk, p9/10 gate, p1/2 /OE.  Out: Q pins.  Clobbers: nothing.
module ls173(input p1, input p2, output p3, output p4, output p5, output p6,
             input p7, input p8, input p9, input p10, input p11, input p12,
             input p13, input p14, input p15, input p16);
  reg [3:0] q; reg en = 0;
  time tchg = 0, tck = 0;
  wire [3:0] d = {p11,p12,p13,p14};
  always @(d) begin
    if ($time > 2000 && $time - tck < 3) q <= #(cfg.d(20,30)) 4'bx;
    tchg = $time;
  end
  always @(posedge p7) if (!p9 && !p10) begin
    tck = $time;
    if ($time > 2000 && $time - tchg < 17) q <= #(cfg.d(20,30)) 4'bx;
    else q <= #(cfg.d(20,30)) d;
  end
  time le = 0; integer ne;
  always @(p1 or p2) begin
    ne = (p1 === 0 && p2 === 0) ? cfg.d(18,27) : cfg.d(11,20);
    cfg.ord(ne, le); en <= #(ne) (p1 === 0 && p2 === 0);
  end
  assign {p6,p5,p4,p3} = en ? q : 4'bz;
endmodule

// Module ls244: dual 4-bit 3-state buffer
// In: A pins, p1,p19 /G.  Out: Y pins.  Clobbers: nothing.
module ls244(input p1, input p2, output p3, input p4, output p5, input p6,
             output p7, input p8, output p9, input p10, input p11,
             output p12, input p13, output p14, input p15, output p16,
             input p17, output p18, input p19, input p20);
  reg ea=0, eb=0; reg [3:0] a, b;
  time la=0, lb=0, lea_=0, leb_=0; integer na, nb, ne1, ne2;
  always @(p8 or p6 or p4 or p2) begin
    na = cfg.d(12,18); cfg.ord(na, la); a <= #(na) {p8,p6,p4,p2};
  end
  always @(p17 or p15 or p13 or p11) begin
    nb = cfg.d(12,18); cfg.ord(nb, lb); b <= #(nb) {p17,p15,p13,p11};
  end
  always @(p1) begin
    ne1 = p1 ? cfg.d(12,20) : cfg.d(20,30); cfg.ord(ne1, lea_); ea <= #(ne1) ~p1;
  end
  always @(p19) begin
    ne2 = p19 ? cfg.d(12,20) : cfg.d(20,30); cfg.ord(ne2, leb_); eb <= #(ne2) ~p19;
  end
  assign {p12,p14,p16,p18} = ea ? a : 4'bz;
  assign {p3,p5,p7,p9}     = eb ? b : 4'bz;
endmodule

// Module osc: 2 MHz oscillator, +DUTY percent high
// In: none.  Out: p8.  Clobbers: nothing.
module osc(output reg p8, input p1, input p7, input p14);
  integer duty = 50;
  initial begin
    p8 = 0;
    if ($value$plusargs("DUTY=%d", duty)) ;
    forever begin
      p8 = 1; #(5.0*duty);
      p8 = 0; #(500 - 5.0*duty);
    end
  end
endmodule

// 2114: /CS tied low on this board. A0..A9 = p5,p6,p7,p4,p3,p2,p1,p17,p16,p15
// Module ram2114.  In: A0-A9, /CS p8, /WE p10, I/O.  Out: I/O.
// Clobbers: mem, cfg.errors, margins.
module ram2114(input p1, input p2, input p3, input p4, input p5, input p6,
               input p7, input p8, input p9, input p10, inout p11,
               inout p12, inout p13, inout p14, input p15, input p16,
               input p17, input p18);
  wire [9:0] a = {p15,p16,p17,p1,p2,p3,p4,p7,p6,p5};
  wire [3:0] io = {p11,p12,p13,p14};
  reg [3:0] mem [0:1023];
  reg [3:0] out; reg oe = 0;
  time ta_chg = 0, td_chg = 0, twf = 0, twr = 0;
  integer tw, tdw, twrec, toh, totw, seq = 0;
  initial begin
    #1;
    case (cfg.ta)
      150: begin tw=90;  tdw=90;  twrec=0;  toh=15; totw=40;  end
      200: begin tw=120; tdw=120; twrec=0;  toh=10; totw=50;  end
      300: begin tw=150; tdw=150; twrec=0;  toh=10; totw=80;  end
      default: begin tw=200; tdw=200; twrec=0; toh=10; totw=100; end
    endcase
  end
  assign {p11,p12,p13,p14} = oe ? out : 4'bz;

  // Task: restart an access. In: none. Out: out/done later. Clobbers: seq.
  integer done = 0;
  task access;
    begin
      seq = seq + 1;
      out <= #(toh) 4'bx;
      done <= #(cfg.ta) seq;
    end
  endtask
  // an access completes only if nothing restarted it meanwhile
  always @(done) if (done == seq && p10 === 1)
    out = (^a === 1'bx) ? 4'bx : mem[a];

  // Task: report a RAM timing violation. In: message. Clobbers: errors.
  task bad(input [255:0] m);
    if ($time > 3000) begin
      cfg.errors = cfg.errors + 1;
      if (cfg.errors < 12) $display("ERR 2114 %0s at %0t", m, $time);
    end
  endtask

  always @(a) begin
    if (p10 === 0) bad("address moved during write");
    if (twr != 0 && $time - twr < twrec) bad("tWR");
    if (twr != 0 && $time > 3000 && $time - twr < 250 && $time - twr < cfg.mwr)
      cfg.mwr = $time - twr;
    ta_chg = $time; access;
  end
  always @(io) td_chg = $time;
  always @(negedge p10) begin
    twf = $time; oe <= #(totw) 1'b0; seq = seq + 1;
  end
  always @(posedge p10) begin
    twr = $time;
    if (twf != 0) begin
      if ($time > 3000 && $time - twf < cfg.mtw) cfg.mtw = $time - twf;
      if ($time > 3000 && $time - td_chg < cfg.mdw) cfg.mdw = $time - td_chg;
      if ($time - twf < tw) bad("tW short");
      if ($time - td_chg < tdw) bad("tDW short");
      if (^io === 1'bx) bad("write data unknown");
      if (^a === 1'bx) bad("write address unknown");
      else mem[a] = io;
    end
    oe <= #10 1'b1; access;
  end
  initial begin #2; oe = 1; end
endmodule

// 2716 450 ns, A0..A10
// Module rom2716: 2716 EPROM, 450 ns
// In: A0-A10, /CE p18, /OE p20.  Out: D0-D7.  Clobbers: nothing.
module rom2716(input p1, input p2, input p3, input p4, input p5, input p6,
               input p7, input p8, output p9, output p10, output p11,
               input p12, output p13, output p14, output p15, output p16,
               output p17, input p18, input p19, input p20, input p21,
               input p22, input p23, input p24);
  wire [10:0] a = {p19,p22,p23,p1,p2,p3,p4,p5,p6,p7,p8};
  reg [7:0] out; reg oe = 0; integer seq = 0;
  // Function: ROM pattern. In: address. Out: byte. Clobbers: nothing.
  function [7:0] rom(input [10:0] x);
    rom = x[7:0] ^ {x[10:8], 5'h15};
  endfunction
  // access timer: data appears 450 ns after the last address or /CE change
  integer done = 0;
  always @(a or p18) begin
    seq = seq + 1; out = 8'bx; done <= #450 seq;
  end
  always @(done) if (done == seq && p18 === 0) out = rom(a);
  always @(p18 or p20) begin
    if (p18 === 0 && p20 === 0) oe <= #120 1'b1;
    else oe <= #100 1'b0;
  end
  assign {p17,p16,p15,p14,p13,p11,p10,p9} = oe ? out : 8'bz;
endmodule

// 6502 bus-functional model: random RAM reads and writes, ROM reads and serial
// port reads and writes, with NMOS data sheet setup and hold times referenced
// to its own phi2.
// Module cpu6502.  In: phi0 p37, db.  Out: phi2 p39, db, ab, rw.
// Clobbers: cfg.errors, margins.
module cpu6502(input p37, output reg p39, inout [7:0] db,
               output reg [15:0] ab, output reg rw);
  localparam ROMRD = 0, RAMRD = 1, RAMWR = 2, RXRD = 3, TXWR = 4;
  reg [7:0] dout; reg drive = 0;
  reg [7:0] shadow [0:511]; reg known [0:511];
  assign db = drive ? dout : 8'bz;
  integer n = 0, i, kind;
  integer reads = 0, writes = 0, roms = 0, rxs = 0, txs = 0, stretched = 0;
  reg [8:0] lastw = 0;
  reg [15:0] na; reg nrw; reg [7:0] nd;
  reg rxv = 1;                            // level on the RXD pin
  time tfall = 0;

  initial begin
    p39 = 0; ab = 16'hC000; rw = 1;
    for (i=0;i<512;i=i+1) known[i] = 0;
  end
  always @(p37) p39 <= #(p37 ? cfg.skew + cfg.rise : cfg.skew) p37;

  // Task: choose the next bus cycle.  RAM is A15=0 (reads A14=0; writes may
  // use A14=1, a mirror), serial is $8000-$BFFF, ROM is $C000-$FFFF.
  // In: none.  Out: na,nrw,nd,kind.  Clobbers: lastw, rxv.
  task pick;
    integer r; reg [8:0] w;
    begin
      r = $urandom % 100; nd = $urandom; nrw = 1;
      w = (($urandom % 3) == 0) ? lastw : $urandom % 512;
      if (r < 35) begin
        kind = RAMWR; nrw = 0; lastw = w;
        na = {1'b0, 1'($urandom), 4'($urandom), w[8], 1'($urandom), w[7:0]};
      end else if (r < 70 && known[w]) begin
        kind = RAMRD;
        na = {2'b00, 4'($urandom), w[8], 1'($urandom), w[7:0]};
      end else if (r < 80) begin
        kind = TXWR; nrw = 0; na = {2'b10, 14'($urandom)};
      end else if (r < 88) begin
        kind = RXRD; na = {2'b10, 14'($urandom)};
        rxv <= #(cfg.tads) $urandom;
      end else begin
        kind = ROMRD; na = {2'b11, 14'($urandom)};
      end
    end
  endtask

  // Function: expected ROM byte. In: address. Out: byte. Clobbers: nothing.
  function [7:0] rom(input [10:0] x);
    rom = x[7:0] ^ {x[10:8], 5'h15};
  endfunction

  time tdb = 0, trd = 0;
  always @(top.n_RD0 or top.n_RD1 or top.n_RD2 or top.n_RD3) trd = $time;
  always @(posedge p39) if (n > 0 && nrw == 1 && kind == RAMRD)
    if ($time - trd < cfg.mrd) cfg.mrd = $time - trd;
  reg [7:0] exp;
  integer xkind;                          // cycle being hold-checked
  reg [15:0] xna;
  event hold_ev;
  always @(db) tdb = $time;

  always @(posedge p39) if (n > 0 && nrw == 0) begin
    dout = 8'bx; drive = 1; dout <= #(cfg.tmds) nd;
  end

  always @(negedge p39) if ($time > 1000) begin
    if (n > 1) check_length;
    tfall = $time;
    if (n > 0 && nrw == 0 && kind == TXWR) txcheck;
    if (n > 0 && nrw == 1) check_setup;
    drive <= #30 1'b0;                  // tHW
    ab <= #30 16'bx; rw <= #30 1'bx;    // tHA, tHRW
    if (n == cfg.cycles) begin
      #600 check_ram;
      $display("RESULT cycles=%0d ramrd=%0d ramwr=%0d romrd=%0d errors=%0d",
               n, reads, writes, roms, cfg.errors);
      $display("MARGIN rd=%0d tdw=%0d tw=%0d wr=%0d",
               cfg.mrd, cfg.mdw, cfg.mtw, cfg.mwr);
      $display("SERIAL rxrd=%0d txwr=%0d stretched=%0d", rxs, txs, stretched);
      $finish;
    end else begin
      pick;
      n = n + 1;
      ab <= #(cfg.tads) na; rw <= #(cfg.tads) nrw;
      if (kind == RAMWR) begin
        shadow[{na[9],na[7:0]}] = nd; known[{na[9],na[7:0]}] = 1;
        writes = writes + 1;
      end
    end
  end

  // Task: a RAM write must last 1500 ns, every other cycle 1000 ns.
  // In: kind, tfall.  Out: none.  Clobbers: cfg.errors, stretched.
  task check_length;
    integer len, want;
    begin
      len = $time - tfall;
      want = (kind == RAMWR) ? 1500 : 1000;
      if (kind == RAMWR) stretched = stretched + 1;
      if (len < want - 100 || len > want + 100) begin
        cfg.errors = cfg.errors + 1;
        if (cfg.errors < 12) $display("ERR cycle length %0d at %0t", len, $time);
      end
    end
  endtask

  // Task: check the TX pin 200 ns after an I/O write.
  // In: nd.  Out: none.  Clobbers: cfg.errors, txs.
  task txcheck;
    reg want;
    begin
      want = nd[0]; txs = txs + 1;
      fork begin
        #200;
        if (top.n_TXD !== want) begin
          cfg.errors = cfg.errors + 1;
          if (cfg.errors < 12)
            $display("ERR TX bit got=%b want=%b at %0t", top.n_TXD, want, $time);
        end
      end join_none
    end
  endtask

  // Task: count one CPU-side error. In: message. Clobbers: errors.
  task fail(input [127:0] m);
    if ($time > 3000) begin
      cfg.errors = cfg.errors + 1;
      if (cfg.errors < 12)
        $display("ERR %0s %s addr=%h got=%h want=%h at %0t", m,
                 xkind==RAMRD ? "RAM" : xkind==RXRD ? "RXD" : "ROM",
                 xna, db, exp, $time);
    end
  endtask

  // Task: data value and tDSU check at phi2 fall.  A serial read drives only
  // D7.  In: kind, na.  Out: none.  Clobbers: exp, counters.
  task check_setup;
    begin
      xkind = kind; xna = na;
      exp = (kind == RAMRD) ? shadow[{na[9],na[7:0]}] :
            (kind == RXRD) ? {rxv, 7'bz} : rom(na[10:0]);
      if (kind == RAMRD) reads = reads + 1;
      else if (kind == RXRD) rxs = rxs + 1;
      else roms = roms + 1;
      if (db !== exp) fail("read");
      else if ($time - tdb < 100) fail("tDSU");
      -> hold_ev;
    end
  endtask

  // tHR: 10 ns after phi2 fall no bit may be driven wrong (Z = bus holds)
  always @(hold_ev) begin : hold
    integer b;
    reg wrong;
    #10 wrong = 0;
    for (b = 0; b < 8; b = b + 1)
      if (db[b] !== exp[b] && db[b] !== 1'bz) wrong = 1;
    if (wrong) fail("tHR");
  end

  // Task: compare every written RAM byte with the 2114. Clobbers: errors.
  task check_ram;
    integer a;
    for (a = 0; a < 512; a = a + 1)
      if (known[a] && {top.U3.mem[2*a+1], top.U3.mem[2*a]} !== shadow[a]) begin
        cfg.errors = cfg.errors + 1;
        if (cfg.errors < 12) $display("ERR array %h at end", a);
      end
  endtask
endmodule
