// =============================================================================
// rc_filter.v  --  the resistor and capacitor on TXD (A13)
// Version : 3.0
// Copyright (c) 2026 Vincent Crabtree.  MIT License, see LICENSE.
// https://github.com/VinCBR900/Nibble6502
// Usage   : `include from board.v.  A digital stand-in for 10 k in series and
//           2.2 nF to ground feeding a TTL-level input: an exponential with a
//           time constant of 85 clocks (21 us at 4 MHz) and one threshold at
//           35 % of the high level.
// History : 3.0  2027-01-01  First release.
// =============================================================================
`ifndef RC_FILTER_V
`define RC_FILTER_V

// Module rc_filter.  In: clk, reset (holds the output high), in.
// Out: out.  Clobbers: its capacitor voltage v.
module rc_filter(clk, reset, in, out);
  input clk, reset, in;
  output out;
  reg [15:0] v = 16'hFFFF;                    // 0 .. full scale
  wire [15:0] gap = in ? ~v : v;              // distance to the rail
  wire [15:0] step = (gap >> 7) + (gap >> 8); // 3/256 of it
  always @(posedge clk)
    if (reset) v <= 16'hFFFF;
    else v <= in ? v + step : v - step;
  assign out = v >= 16'h599A;
endmodule

`endif
