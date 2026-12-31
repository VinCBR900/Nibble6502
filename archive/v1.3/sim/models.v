// File    : models.v
// Version : 1.2
// Purpose : Delay-annotated models of the parts in design.py, ports named by
//           package pin number, plus a 6502 bus-functional model.
// Usage   : compiled by sim.py with the generated top.v.  Plusargs:
//             +TTL=0|1|2|3     TTL delays typ, max, min(typ/3), random
//             +TADS=n          6502 address/RW valid after phi2 fall (ns)
//             +TMDS=n          6502 write data valid after phi2 rise (ns)
//             +SKEW=n          6502 phi0-in to phi2-out delay (ns)
//             +TA=n            2114 speed grade, 150/200/300/450
//             +CYCLES=n +SEED=n
//             +MINDIV=n        minimum TTL delay = typ/n (default 3)
//             +RISE=n          extra phi2 rising-edge delay (ns)
//             +ROMCODE=1       no RAM read straight after a RAM write
//                              (i.e. the program runs from ROM)
// History : 1.0  2026-12-28  First release.
//           1.1  2026-12-29  Setup/hold checked at the real phi2 fall;
//                            floating bus holds by capacitance for tHR;
//                            +RISE; whole RAM array verified at end.
//           1.2  2026-12-29  Gate and latch outputs keep event order; RAM/ROM
//                            access timers cannot complete early; LS173
//                            setup/hold breach captures x; margins reported;
//                            +MINDIV, +ROMCODE; module headers.
`timescale 1ns/1ps

// Module cfg.  In: plusargs.  Out: settings, counters and margins, shared.  Clobbers: nothing.
module cfg;
  integer ttl=1, tads=300, tmds=200, skew=30, rise=10, ta=150, cycles=4000;
  integer seed=1, mindiv=3, romcode=0;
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
    if ($value$plusargs("SEED=%d", seed)) ;
    if ($value$plusargs("MINDIV=%d", mindiv)) ;
    if ($value$plusargs("ROMCODE=%d", romcode)) ;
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

// Modules inv, nand2, nand3.  In: a,b,c.  Out: y.  Clobbers: nothing.
// Gate primitives.  Output events are kept in input order (a short delay may
// not overtake an earlier long one), otherwise a stale value could stick.
// Module inv.  In: a.  Out: y.  Clobbers: nothing.
module inv(input a, output reg y);
  time tl = 0; integer n;
  always @(a) begin
    n = cfg.d(10,15); if ($time + n < tl) n = tl - $time; tl = $time + n;
    y <= #(n) ~a;
  end
endmodule
// Module nand2.  In: a,b.  Out: y.  Clobbers: nothing.
module nand2(input a, input b, output reg y);
  time tl = 0; integer n;
  always @(a or b) begin
    n = cfg.d(10,15); if ($time + n < tl) n = tl - $time; tl = $time + n;
    y <= #(n) ~(a & b);
  end
endmodule
// Module nand3.  In: a,b,c.  Out: y.  Clobbers: nothing.
module nand3(input a, input b, input c, output reg y);
  time tl = 0; integer n;
  always @(a or b or c) begin
    n = cfg.d(10,15); if ($time + n < tl) n = tl - $time; tl = $time + n;
    y <= #(n) ~(a & b & c);
  end
endmodule

// Module ls04: hex inverter
// In: p1,3,5,9,11,13.  Out: p2,4,6,8,10,12.  Clobbers: nothing.
module ls04(input p1, output p2, input p3, output p4, input p5, output p6,
            input p9, output p8, input p11, output p10, input p13,
            output p12, input p7, input p14);
  inv a(p1,p2), b(p3,p4), c(p5,p6), d(p9,p8), e(p11,p10), f(p13,p12);
endmodule

// Module ls00: quad 2-input NAND
// In: p1,2,4,5,9,10,12,13.  Out: p3,6,8,11.  Clobbers: nothing.
module ls00(input p1, input p2, output p3, input p4, input p5, output p6,
            input p9, input p10, output p8, input p12, input p13,
            output p11, input p7, input p14);
  nand2 a(p1,p2,p3), b(p4,p5,p6), c(p9,p10,p8), d(p12,p13,p11);
endmodule

// Module ls10: triple 3-input NAND
// In: p1-5,9-11,13.  Out: p6,8,12.  Clobbers: nothing.
module ls10(input p1, input p2, input p13, output p12, input p3, input p4,
            input p5, output p6, input p9, input p10, input p11, output p8,
            input p7, input p14);
  nand3 a(p1,p2,p13,p12), b(p3,p4,p5,p6), c(p9,p10,p11,p8);
endmodule

// one D flip-flop with async preset/clear
// Module dff74.  In: clr_n,d,ck,pre_n.  Out: q,qn.  Clobbers: nothing.
module dff74(input clr_n, input d, input ck, input pre_n,
             output reg q, output reg qn);
  initial begin q = 0; qn = 1; end
  always @(posedge ck) if (clr_n & pre_n) begin
    if (d !== q) begin
      if (d) begin q <= #(cfg.d(13,25)) 1'b1; qn <= #(cfg.d(25,40)) 1'b0; end
      else   begin q <= #(cfg.d(25,40)) 1'b0; qn <= #(cfg.d(13,25)) 1'b1; end
    end
  end
endmodule

// Module ls74: dual D flip-flop
// In: p1-4,10-13.  Out: p5,6,8,9.  Clobbers: nothing.
module ls74(input p1, input p2, input p3, input p4, output p5, output p6,
            output p8, output p9, input p10, input p11, input p12,
            input p13, input p7, input p14);
  dff74 a(p1,p2,p3,p4,p5,p6), b(p13,p12,p11,p10,p9,p8);
endmodule

// transparent latch bit with setup/hold check.  d->q and g->q delays.
// Module latbit.  In: d,g.  Out: q.  Clobbers: cfg.errors.
module latbit #(parameter TDQT=12, TDQM=18, TGQT=20, TGQM=30,
                          TSU=5, TH=20)
              (input d, input g, output reg q);
  time td = 0, tg = 0, tl = 0;
  integer n;
  always @(d) begin
    if (g === 1'b0 && $time > 2000 && $time - tg < TH) begin
      cfg.errors = cfg.errors + 1;
      $display("ERR %m hold %0d at %0t", $time - tg, $time);
    end
    td = $time;
    if (g === 1'b1) begin n = cfg.d(TDQT,TDQM); upd; end
  end
  always @(g) begin
    if (g === 1'b1) begin n = cfg.d(TGQT,TGQM); upd; end
    else if (g === 1'b0) begin
      tg = $time;
      if ($time > 2000 && $time - td < TSU) begin
        cfg.errors = cfg.errors + 1;
        $display("ERR %m setup %0d at %0t", $time - td, $time);
      end
    end
  end
  // Task: schedule q<=d in order. In: n (ns). Clobbers: n, tl.
  task upd;
    begin
      if ($time + n < tl) n = tl - $time;
      tl = $time + n;
      q <= #(n) d;
    end
  endtask
endmodule

// Module ls373: octal transparent latch
// In: D pins, p1 /OE, p11 LE.  Out: Q pins.  Clobbers: cfg.errors.
module ls373(input p1, output p2, input p3, input p4, output p5, output p6,
             input p7, input p8, output p9, input p10, input p11,
             output p12, input p13, input p14, output p15, output p16,
             input p17, input p18, output p19, input p20);
  wire [7:0] d = {p18,p17,p14,p13,p8,p7,p4,p3};
  wire [7:0] q;
  genvar i;
  generate for (i=0;i<8;i=i+1) begin : b
    latbit l(d[i], p11, q[i]);
  end endgenerate
  assign {p19,p16,p15,p12,p9,p6,p5,p2} = p1 ? 8'bz : q;
endmodule

// Module ls75: 4-bit latch, two enables
// In: D pins, p4, p13.  Out: Q and /Q pins.  Clobbers: cfg.errors.
module ls75(output p1, input p2, input p3, input p4, input p5, input p6,
            input p7, output p8, output p9, output p10, output p11,
            input p12, input p13, output p14, output p15, output p16);
  wire q0,q1,q2,q3;
  latbit #(15,27,15,27,20,5) a(p2,p13,q0), b(p3,p13,q1),
                             c(p6,p4,q2),  d(p7,p4,q3);
  assign p16=q0, p15=q1, p10=q2, p9=q3;
  assign p1=~q0, p14=~q1, p11=~q2, p8=~q3;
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
// Module ram2114.  In: A0-A9, /CS p8, /WE p10, I/O.  Out: I/O.  Clobbers: mem, cfg.errors, margins.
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
      200: begin tw=100; tdw=100; twrec=20; toh=10; totw=40;  end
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

// 6502 bus-functional model: random ROM reads, RAM reads and RAM writes,
// with NMOS datasheet setup and hold times referenced to its own phi2.
// Module cpu6502.  In: phi0 p37, db.  Out: phi2 p39, db, ab, rw.  Clobbers: cfg.errors, margins.
module cpu6502(input p37, output reg p39, inout [7:0] db,
               output reg [15:0] ab, output reg rw);
  reg [7:0] dout; reg drive = 0;
  reg [7:0] shadow [0:511]; reg known [0:511];
  assign db = drive ? dout : 8'bz;
  integer n = 0, i, kind, last = 0, reads = 0, writes = 0, roms = 0;
  reg [8:0] lastw = 0;
  reg [15:0] na; reg nrw; reg [7:0] nd;

  initial begin
    p39 = 0; ab = 16'h8000; rw = 1;
    for (i=0;i<512;i=i+1) known[i] = 0;
  end
  always @(p37) p39 <= #(p37 ? cfg.skew + cfg.rise : cfg.skew) p37;

  // Task: choose the next bus cycle. Out: na,nrw,nd,kind. Clobbers: lastw.
  task pick;
    integer r; reg [8:0] w; reg wasw;
    begin
      wasw = (n > 0 && nrw == 0);
      r = $urandom % 100; nd = $urandom; nrw = 1;
      w = (($urandom % 3) == 0) ? lastw : $urandom % 512;
      if (r < 35) begin kind = 2; nrw = 0; lastw = w;
                        na = {1'b0, 6'($urandom), w}; end
      else if (r < 75 && known[w] && !(cfg.romcode != 0 && wasw)) begin kind = 1;
                        na = {1'b0, 6'($urandom), w}; end
      else begin kind = 0; na = {1'b1, 15'($urandom)}; end
    end
  endtask

  // Function: expected ROM byte. In: address. Out: byte. Clobbers: nothing.
  function [7:0] rom(input [10:0] x);
    rom = x[7:0] ^ {x[10:8], 5'h15};
  endfunction

  time tdb = 0, trd = 0;
  always @(top.n_RD0 or top.n_RD1 or top.n_RD2 or top.n_RD3) trd = $time;
  always @(posedge p39) if (n > 0 && nrw == 1 && kind == 1)
    if ($time - trd < cfg.mrd) cfg.mrd = $time - trd;
  reg [7:0] exp;
  reg [1:0] xkind;                      // cycle being hold-checked
  reg [15:0] xna;
  event hold_ev;
  always @(db) tdb = $time;

  always @(posedge p39) if (n > 0 && nrw == 0) begin
    dout = 8'bx; drive = 1; dout <= #(cfg.tmds) nd;
  end

  always @(negedge p39) if ($time > 1000) begin
    if (n > 0 && nrw == 1) check_setup;
    drive <= #30 1'b0;                  // tHW
    ab <= #30 16'bx; rw <= #30 1'bx;    // tHA, tHRW
    if (n == cfg.cycles) begin
      #600 check_ram;
      $display("RESULT cycles=%0d ramrd=%0d ramwr=%0d romrd=%0d errors=%0d",
               n, reads, writes, roms, cfg.errors);
      $display("MARGIN rd=%0d tdw=%0d tw=%0d wr=%0d",
               cfg.mrd, cfg.mdw, cfg.mtw, cfg.mwr);
      $finish;
    end else begin
      pick;
      n = n + 1;
      ab <= #(cfg.tads) na; rw <= #(cfg.tads) nrw;
      if (nrw == 0) begin
        shadow[na[8:0]] = nd; known[na[8:0]] = 1; writes = writes + 1;
      end
    end
  end

  // Task: count one CPU-side error. In: message. Clobbers: errors.
  task fail(input [127:0] m);
    if ($time > 3000) begin
      cfg.errors = cfg.errors + 1;
      if (cfg.errors < 12)
        $display("ERR %0s %s addr=%h got=%h want=%h at %0t", m,
                 xkind==1 ? "RAM" : "ROM", xna, db, exp, $time);
    end
  endtask

  // Task: data value and tDSU check at phi2 fall. Clobbers: exp, counters.
  task check_setup;
    begin
      xkind = kind; xna = na;
      exp = (kind == 1) ? shadow[na[8:0]] : rom(na[10:0]);
      if (kind == 1) reads = reads + 1; else roms = roms + 1;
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
