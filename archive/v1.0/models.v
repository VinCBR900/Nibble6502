// File    : models.v
// Version : 1.0
// Purpose : Delay-annotated models of the parts in design.py, ports named by
//           package pin number, plus a 6502 bus-functional model.
// Usage   : compiled by sim.py with the generated top.v.  Plusargs:
//             +TTL=0|1|2|3     TTL delays typ, max, min(typ/3), random
//             +TADS=n          6502 address/RW valid after phi2 fall (ns)
//             +TMDS=n          6502 write data valid after phi2 rise (ns)
//             +SKEW=n          6502 phi0-in to phi2-out delay (ns)
//             +TA=n            2114 speed grade, 150/200/300/450
//             +CYCLES=n +SEED=n
// History : 1.0  2026-12-28  First release.
`timescale 1ns/1ps

module cfg;
  integer ttl=1, tads=300, tmds=200, skew=30, ta=150, cycles=4000, seed=1;
  integer errors=0;
  initial begin
    if ($value$plusargs("TTL=%d", ttl)) ;
    if ($value$plusargs("TADS=%d", tads)) ;
    if ($value$plusargs("TMDS=%d", tmds)) ;
    if ($value$plusargs("SKEW=%d", skew)) ;
    if ($value$plusargs("TA=%d", ta)) ;
    if ($value$plusargs("CYCLES=%d", cycles)) ;
    if ($value$plusargs("SEED=%d", seed)) ;
  end
  // Function: pick a delay. In: typ,max (ns). Out: delay. Clobbers: seed.
  function integer d(input integer typ, input integer mx);
    case (ttl)
      0: d = typ;
      1: d = mx;
      2: d = typ/3;
      default: d = typ/3 + ($urandom % (mx - typ/3 + 1));
    endcase
  endfunction
endmodule

// inverter / nand primitives
module inv(input a, output reg y);
  always @(a) y <= #(cfg.d(10,15)) ~a;
endmodule
module nand2(input a, input b, output reg y);
  always @(a or b) y <= #(cfg.d(10,15)) ~(a & b);
endmodule
module nand3(input a, input b, input c, output reg y);
  always @(a or b or c) y <= #(cfg.d(10,15)) ~(a & b & c);
endmodule

module ls04(input p1, output p2, input p3, output p4, input p5, output p6,
            input p9, output p8, input p11, output p10, input p13,
            output p12, input p7, input p14);
  inv a(p1,p2), b(p3,p4), c(p5,p6), d(p9,p8), e(p11,p10), f(p13,p12);
endmodule

module ls00(input p1, input p2, output p3, input p4, input p5, output p6,
            input p9, input p10, output p8, input p12, input p13,
            output p11, input p7, input p14);
  nand2 a(p1,p2,p3), b(p4,p5,p6), c(p9,p10,p8), d(p12,p13,p11);
endmodule

module ls10(input p1, input p2, input p13, output p12, input p3, input p4,
            input p5, output p6, input p9, input p10, input p11, output p8,
            input p7, input p14);
  nand3 a(p1,p2,p13,p12), b(p3,p4,p5,p6), c(p9,p10,p11,p8);
endmodule

// one D flip-flop with async preset/clear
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

module ls74(input p1, input p2, input p3, input p4, output p5, output p6,
            output p8, output p9, input p10, input p11, input p12,
            input p13, input p7, input p14);
  dff74 a(p1,p2,p3,p4,p5,p6), b(p13,p12,p11,p10,p9,p8);
endmodule

// transparent latch bit with setup/hold check.  d->q and g->q delays.
module latbit #(parameter TDQT=12, TDQM=18, TGQT=20, TGQM=30,
                          TSU=5, TH=20)
              (input d, input g, output reg q);
  time td = 0, tg = 0;
  always @(d) begin
    if (g === 1'b0 && $time > 2000 && $time - tg < TH) begin
      cfg.errors = cfg.errors + 1;
      $display("ERR %m hold %0d at %0t", $time - tg, $time);
    end
    td = $time;
    if (g === 1'b1) q <= #(cfg.d(TDQT,TDQM)) d;
  end
  always @(g) begin
    if (g === 1'b1) q <= #(cfg.d(TGQT,TGQM)) d;
    else if (g === 1'b0) begin
      tg = $time;
      if ($time > 2000 && $time - td < TSU) begin
        cfg.errors = cfg.errors + 1;
        $display("ERR %m setup %0d at %0t", $time - td, $time);
      end
    end
  end
endmodule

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

module ls75(output p1, input p2, input p3, input p4, input p5, input p6,
            input p7, output p8, output p9, output p10, output p11,
            input p12, input p13, output p14, output p15, output p16);
  wire q0,q1,q2,q3;
  latbit #(15,27,15,27,20,5) a(p2,p13,q0), b(p3,p13,q1),
                             c(p6,p4,q2),  d(p7,p4,q3);
  assign p16=q0, p15=q1, p10=q2, p9=q3;
  assign p1=~q0, p14=~q1, p11=~q2, p8=~q3;
endmodule

module ls173(input p1, input p2, output p3, output p4, output p5, output p6,
             input p7, input p8, input p9, input p10, input p11, input p12,
             input p13, input p14, input p15, input p16);
  reg [3:0] q; reg en = 0;
  time tchg = 0, tck = 0;
  wire [3:0] d = {p11,p12,p13,p14};
  always @(d) begin
    if ($time > 2000 && $time - tck < 3) begin
      cfg.errors = cfg.errors + 1; $display("ERR %m hold at %0t", $time);
    end
    tchg = $time;
  end
  always @(posedge p7) if (!p9 && !p10) begin
    tck = $time;
    if ($time > 2000 && $time - tchg < 17) begin
      q <= #(cfg.d(20,30)) 4'bx;
    end else
      q <= #(cfg.d(20,30)) d;
  end
  always @(p1 or p2) begin
    if (p1 === 0 && p2 === 0) en <= #(cfg.d(18,27)) 1'b1;
    else                      en <= #(cfg.d(11,20)) 1'b0;
  end
  assign {p6,p5,p4,p3} = en ? q : 4'bz;
endmodule

module ls244(input p1, input p2, output p3, input p4, output p5, input p6,
             output p7, input p8, output p9, input p10, input p11,
             output p12, input p13, output p14, input p15, output p16,
             input p17, output p18, input p19, input p20);
  reg ea=0, eb=0; reg [3:0] a, b;
  always @(p8 or p6 or p4 or p2) a <= #(cfg.d(12,18)) {p8,p6,p4,p2};
  always @(p17 or p15 or p13 or p11) b <= #(cfg.d(12,18)) {p17,p15,p13,p11};
  always @(p1)  ea <= #(p1 ? cfg.d(12,20) : cfg.d(20,30)) ~p1;
  always @(p19) eb <= #(p19 ? cfg.d(12,20) : cfg.d(20,30)) ~p19;
  assign {p12,p14,p16,p18} = ea ? a : 4'bz;
  assign {p3,p5,p7,p9}     = eb ? b : 4'bz;
endmodule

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

  // Task: restart an access. In: none. Out: out/oe later. Clobbers: seq.
  task access;
    integer s;
    begin
      seq = seq + 1; s = seq;
      out <= #(toh) 4'bx;
      fork
        begin
          #(cfg.ta);
          if (s == seq && p10 === 1) out = (^a === 1'bx) ? 4'bx : mem[a];
        end
      join_none
    end
  endtask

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
    ta_chg = $time; access;
  end
  always @(io) td_chg = $time;
  always @(negedge p10) begin
    twf = $time; oe <= #(totw) 1'b0; seq = seq + 1;
  end
  always @(posedge p10) begin
    twr = $time;
    if (twf != 0) begin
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
  always @(a or p18) begin : acc
    integer s;
    seq = seq + 1; s = seq; out = 8'bx;
    fork
      begin #450; if (s == seq && p18 === 0) out = rom(a); end
    join_none
  end
  always @(p18 or p20) begin
    if (p18 === 0 && p20 === 0) oe <= #120 1'b1;
    else oe <= #100 1'b0;
  end
  assign {p17,p16,p15,p14,p13,p11,p10,p9} = oe ? out : 8'bz;
endmodule

// 6502 bus-functional model: random ROM reads, RAM reads and RAM writes,
// with NMOS datasheet setup and hold times referenced to its own phi2.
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
  always @(p37) p39 <= #(cfg.skew) p37;

  // Task: choose the next bus cycle. Out: na,nrw,nd,kind. Clobbers: lastw.
  task pick;
    integer r; reg [8:0] w;
    begin
      r = $urandom % 100; nd = $urandom; nrw = 1;
      w = (($urandom % 3) == 0) ? lastw : $urandom % 512;
      if (r < 35) begin kind = 2; nrw = 0; lastw = w;
                        na = {1'b0, 6'($urandom), w}; end
      else if (r < 75 && known[w]) begin kind = 1;
                        na = {1'b0, 6'($urandom), w}; end
      else begin kind = 0; na = {1'b1, 15'($urandom)}; end
    end
  endtask

  // Function: expected ROM byte. In: address. Out: byte. Clobbers: nothing.
  function [7:0] rom(input [10:0] x);
    rom = x[7:0] ^ {x[10:8], 5'h15};
  endfunction

  always @(negedge p39) if ($time > 1000) begin
    pick;
    drive <= #30 1'b0;                  // tHW
    ab <= #30 16'bx; rw <= #30 1'bx;    // tHA, tHRW
    ab <= #(cfg.tads) na; rw <= #(cfg.tads) nrw;
    fork : cyc
      begin
        @(posedge p39);
        if (nrw == 0) begin
          dout = 8'bx; drive = 1;
          dout <= #(cfg.tmds) nd;
        end else begin
          #(500 - 100);                 // phi2 fall - tDSU
          check;
          #(110);                       // tHR = 10 after phi2 fall
          check;
        end
      end
    join_none
    if (nrw == 0) begin shadow[na[8:0]] = nd; known[na[8:0]] = 1; end
    n = n + 1;
    if (n > cfg.cycles) begin
      $display("RESULT cycles=%0d ramrd=%0d ramwr=%0d romrd=%0d errors=%0d",
               n-1, reads/2, writes, roms/2, cfg.errors);
      $finish;
    end
    if (nrw == 0) writes = writes + 1;
  end

  // Task: compare read data with expectation. Clobbers: counters.
  task check;
    reg [7:0] e;
    begin
      e = (kind == 1) ? shadow[na[8:0]] : rom(na[10:0]);
      if (kind == 1) reads = reads + 1; else roms = roms + 1;
      if (db !== e && $time > 3000) begin
        cfg.errors = cfg.errors + 1;
        if (cfg.errors < 12)
          $display("ERR read %s addr=%h got=%h want=%h at %0t",
                   kind==1 ? "RAM" : "ROM", na, db, e, $time);
      end
    end
  endtask
endmodule
