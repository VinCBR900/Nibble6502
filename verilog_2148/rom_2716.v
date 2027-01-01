// =============================================================================
// rom_2716.v  --  synchronous model of one board IC
// Version : 3.0
// Copyright (c) 2026 Vincent Crabtree.  MIT License, see LICENSE.
// https://github.com/VinCBR900/Nibble6502
// Usage   : `include from board.v.  Needs rom_init.vh (see mkrom.py).
//           Registers change on the rising edge of clk.  Tri-state outputs are
//           data plus an output-enable.  Gate delays are not modelled (see
//           hardware_2148/sim for the timing simulation).
// History : 1.0  2026-12-30  First release (in chips.v), hardware 2.0.
//           1.1  2026-12-31  Copyright, licence and repository URL added.
//           1.2  2026-12-31  Moved from chips.v to its own file.
//           3.0  2027-01-01  Copy for the 2148 / 6502A board (4 MHz clk).
// =============================================================================
`ifndef ROM_2716_V
`define ROM_2716_V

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
