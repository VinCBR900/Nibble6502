# nibble6502 - a Minimal 6502 SBC with 1k x 4 bit SRAM for memory

Copyright (c) 2026 Vincent Crabtree. [MIT License](LICENSE), except the borrowed
files listed under [Credits](#credits-and-licences).

<https://github.com/VinCBR900/Nibble6502>

Based on the Acorn Electron concept but implemented with SRAM, this design uses implements a small 6502 computer whose only RAM is **one 1K x 4 bit SRAM**, implemented as
512 bytes. The 6502 is clocked at 1Mhz and each RAM access requires two  nibble accesses. A 2716 EPROM holds pBASIC (my very small Tiny BASIC subset), a
serial driver and a BASIC Mandelbrot demo. The repo holds **two versions of the board**,
each with KiCad hardware, firmware and a Verilog model that runs in 8bitworkshop.

**Status: nothing has been actually built.** 
Everything here is checked in simulation.
Version 1 holds the CPU clock high longer than the 6502 data sheet technically
allows on RAM writes, like the BBC micro. Version 2 keeps a normal clock and
sends serial data on an address line. See [Risks](#risks-to-check-on-the-bench).

## The two versions

**Version 1, the 2114 board, came first** (December 2026). It is built around the
cheap RAM and CPU. **Version 2, the 2148 / 6502A board, came second** (January
2027) and asks if faster RAM and CPU save logic, then I relized can use a slower 6502 for same result. 

| | Version 1: 2114 (first) | Version 2: 2148 (second) |
|---|---|---|
| Folders | `hardware/`, `firmware/`, `verilog/` | `hardware_2148/`, `firmware_2148/`, `verilog_2148/` |
| CPU | 6502 at 1 MHz | Either 6502 @ 0.5MHz or 6502A (2 MHz part) at 1 MHz; see [CPU options](#cpu-options-for-version-2) |
| RAM | 2114AL-3 (150ns) | Either 2114AL-3 (150ns) with 0.5Mhz 6502 or 2148H (70ns or faster) with 1MHz 6502A  |
| Oscillator | 2MHz | 2Mhz (6502) or 4MHz (6502A) |
| TTL packages | 8 | 5 |
| RAM write | CPU clock stretched to 1.5 us | normal 1 us cycle with 6502A |
| Serial transmit | latch (74LS173) written at $8000 | address line A13 through R and C |
| Serial receive | `/IRQ`, then reads RXD at $8000 | `/IRQ` only |
| RAM / ROM at | $0000 / $C000 | $0000 / $8000 |
| Code run from RAM | normal | holds TXD low while it runs |
| Demo, simulated CPU time | about 6 minutes | about 5.5 minutes |
| Speed in 8bitworkshop | 2 clocks per CPU cycle (3 for a RAM write) | 4 clocks, so about half as fast |

The same on both: one 1K x 4 RAM used as 512 bytes (A8 ignored), 352 bytes for
BASIC programs, a 2716, 9600 (4800 baud with 0.5Mhz clock) 8N1 half duplex, and the J2 serial pinout.

Which to build:

* **Version 1** uses the cheaper, slower parts, and its TXD is a real logic
  output. Its doubtful point is the stretched clock.
* **Version 2** has three fewer TTL chips and a clock within the data sheet. It
  needs faster, dearer parts, and its serial transmit is the less conventional
  circuit.
* **No 6502A?** Version 2 also runs with an ordinary 1 MHz 6502 at half speed.
  See [CPU options](#cpu-options-for-version-2).

## Try it in 8bitworkshop

* [Version 1: 2114 board](https://8bitworkshop.com/latest/?githubURL=https%3A%2F%2Fgithub.com%2FVinCBR900%2FNibble6502%2Ftree%2Fmain%2Fverilog&platform=verilog&file=nibble6502.v)
* [Version 2: 2148 / 6502A board](https://8bitworkshop.com/latest/?githubURL=https%3A%2F%2Fgithub.com%2FVinCBR900%2FNibble6502%2Ftree%2Fmain%2Fverilog_2148&platform=verilog&file=nibble6502.v)

8bitworkshop keeps one local copy of a repository's files, so when you switch
version it should ask whether to replace them. Answer OK; edits you made there
are lost. (This comes from reading its source, not from trying it in a browser.)

Keyword matching is 2 characters - full keywords work but use 2 to save memory.

* `LI` lists the demo and `RU` runs it. The picture takes several minutes.
* `ESC` is Ctrl-C.
* Type `NE` before entering your own program. Line numbers must go up.

```
NE
10 ASK A
20 PR A*A
RU
```

## Files

| Folder | Contents |
|---|---|
| `hardware/`, `hardware_2148/` | `design.py` (the netlist, edit this), `build.py`, `netlist.txt`, `kicad/` (project, schematic, PDF, netlist export), `sim/` (timing simulation) |
| `firmware/`, `firmware_2148/` | pBASIC, serial driver, demo and test ROM sources, built images, tests |
| `verilog/`, `verilog_2148/` | The board in Verilog, one file per chip type, wired by `board.v`. Both are at the top level so that 8bitworkshop can open them |
| `archive/` | Earlier versions, for comparison only |

## Version 1 hardware: 2114 board

### Parts

| Ref | Part | Job |
|---|---|---|
| X1 | 2 MHz TTL oscillator | clock |
| U1 | 6502 (1 MHz NMOS) | CPU |
| U2 | 2716 | ROM |
| U3 | 2114AL-3 150ns| SRAM |
| U4 | **74LS76A** dual JK | PHI0 and nibble select |
| U5 | 74LS27 | write decode, clock delay |
| U6 | 74LS10 | write stretch, /WE |
| U7 | 74LS138 | address decode |
| U8 | 74LS257 | write nibble multiplexer |
| U9 | 74LS173 | serial transmit bit |
| U10 | 74LS244 | high nibble read, serial receive |
| U11 | 74LS173 | low nibble read latch |
| J2 | 3 pins: 1 GND, 2 TXD, 3 RXD | serial, TTL levels |

U3 must be 150ns speed grade or faster.

The schematic is in `hardware/kicad/nibble6502.pdf`.

### How it works

A 2 MHz clock gives 500 ns slots. A read takes two slots (1 us). A RAM write
takes three (1.5 us).

* U4 FF1 is PHI0. It toggles each slot and holds while `HOLD_N` is low.
* U4 FF2 is `NSEL`, the 2114's A0: 0 for the low nibble, 1 for the high nibble.
  2114 A1-A8 are CPU A0-A7 and 2114 A9 is CPU A9.
* **Read:** the low nibble is read while PHI2 is low and latched in U11 as PHI2
  rises. `NSEL` is then set, and the high nibble passes through U10 while PHI2
  is high.
* **Write:** `HOLD_N` stretches PHI2 high by one slot, so there are two `/WE`
  pulses while the CPU holds its data: D0-D3 first, then D4-D7, through U8.
* The flip-flop clock is `CLK2` delayed by two U5 gates, so `/WE` ends before
  the 2114 address moves.

### Why RAM writes stretch the clock

A read can use both halves of the cycle. The address is already valid while
PHI2 is low, so the RAM gives the low nibble then and the high nibble while
PHI2 is high. A write cannot: the 6502 may not drive its data until 200 ns
after PHI2 rises, so both nibbles must be written in the high half. The 300 ns
left is too short for two writes timed from a 2 MHz clock.

So `HOLD_N` stops the PHI0 flip-flop from toggling for one 500 ns slot:

```
read:   PHI2  ____/~~~~\          1 us
write:  PHI2  ____/~~~~~~~~~\     1.5 us, two /WE pulses while high
```

The CPU sees one long cycle. Only RAM writes are affected; the demo runs about
5 % slower for it. The serial bit timing loops write no RAM, so they keep their
timing. `RDY` cannot do this job, as an NMOS 6502 ignores it during writes.

```
WP     = NOR(A15, R/W, /PHI0)          write to RAM
HOLD_N = NAND(WP, /NSEL, WP)
/WE    = NAND(WP, CLK2, CLK2)
U7 (enabled by PHI2; C B A = A15 A14 R/W):
    Y1 = /RDRAM    Y4 = /IOWR    Y5 = /IORD    Y7 = /ROMOE
```

### RAM read timing

Ideal edges, no gate delays. One column is 25 ns.

```
             |       slot 1      |       slot 2      |
ns           0                   500                 1000

CLK2         __________/‾‾‾‾‾‾‾‾‾\_________/‾‾‾‾‾‾‾‾‾\_____
PHI0, PHI2   ____________________/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\_____
A0-A15       ------------<          address           >----
/RDRAM       ‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\__________________/‾‾‾‾
NSEL (A0)    _______________________/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\_____
2114 I/O     -----------------< low >-----<    high   >----
U11 latch                        ^ low nibble captured
D0-D3        -----------------------<     from U11    >----
D4-D7        -----------------------------<  from U10 >----
6502 reads                                           ^
/WE          ‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾
```

### RAM write timing

```
             |       slot 1      |       slot 2      |       slot 3      |
ns           0                   500                 1000                1500

CLK2         __________/‾‾‾‾‾‾‾‾‾\_________/‾‾‾‾‾‾‾‾‾\_________/‾‾‾‾‾‾‾‾‾\_____
PHI0, PHI2   ____________________/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\_____
A0-A15       ------------<                    address                     >----
WP           ____________________/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\_____
HOLD_N       ‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\___________________/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾
NSEL (A0)    ________________________________________/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\_____
D0-D7        ----------------------------<         CPU write data         >----
/WE          ‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\_________/‾‾‾‾‾‾‾‾‾\_________/‾‾‾‾‾
2114 I/O     -------------------------------< D0-D3 >-----------< D4-D7 >------
```

`RDY` is high in both diagrams: the board ties it high through R2 and never
uses it. The write cycle is lengthened by holding PHI0, not by `RDY`.

Address is valid at most 300 ns after PHI2 falls. CPU write data is valid at
most 200 ns after PHI2 rises.

### Memory map

| Address | Device |
|---|---|
| $0000-$3FFF | 512 bytes RAM. A8 is ignored, repeats every 1K |
| $4000-$7FFF | writes reach the RAM, reads return nothing |
| $8000-$BFFF | serial port: read D7 = RXD, write D0 = TXD |
| $C000-$FFFF | 2716, repeats every 2K (image built for $F800-$FFFF) |

Because A8 is not connected, pages 0 and 1 are the same and pages 2 and 3 the same.  This means page 0 is used for both ZP and stack. The stack grows down through the unused top of page 0, and
pages 2 and 3 are the same, used only for BASIC program store.

### RAM speed calculation

The tight path is the low nibble read, which must finish while PHI2 is low.

| Term | ns |
|---|---|
| PHI2 low time (one slot) | 500 |
| less 6502 address set-up, TADS max | -300 |
| less 74LS173A data set-up | -17 |
| **Available for RAM access** | **183** |

So 150 ns fits and 200 ns does not. The ROM has about 600 ns for a 450 ns 2716.
The oscillator should be 45-55 % duty; 40-60 % also passed in simulation.

### Serial port

9600 baud, 8N1, bit-banged by the firmware. RXD also drives `/IRQ`, so the start
bit interrupts the CPU. It is **half duplex**: a character that arrives while
the board is sending may be lost. In simulation the receiver accepts a sender up
to 5 % fast or slow.

Connect a USB serial adapter to J2, crossing TXD and RXD. J2 levels are TTL: use
a 5 V adapter, or a 3.3 V adapter whose inputs are 5 V tolerant. When pasting a
program, set the terminal to 2 ms per character and 100 ms per line.

## Version 2 hardware: 2148 / 6502A board

The 2148H is fast enough to be written twice inside a normal 1 MHz cycle, so the
clock is never stretched and the 74LS27 and 74LS10 go. The serial port loses its
latch and its input buffer.

### Parts

| Ref | Part | Job |
|---|---|---|
| X1 | 4 MHz TTL oscillator | clock |
| U1 | 6502A run at 1 MHz (see [CPU options](#cpu-options-for-version-2)) | CPU |
| U2 | 2716 | ROM |
| U3 | 2148H, 70 ns or faster | SRAM |
| U4 | 74LS76A dual JK | PHI0 and quadrature clock |
| U7 | 74LS139 | address decode, write pulse |
| U8 | 74LS257 | write nibble multiplexer |
| U10 | 74LS244 | high nibble read, A0 delay |
| U11 | 74LS173 | low nibble read latch |
| R4, C15 | 10k, 2n2 | TXD filter |
| J2 | 3 pins: 1 GND, 2 TXD, 3 RXD | serial, TTL levels |

The schematic is in `hardware_2148/kicad/nibble6502_2148.pdf`. Reference numbers
match version 1; U5, U6 and U9 are not used.

### How it works

U4 divides 4 MHz into two 1 MHz square waves, PHI0 and `QUAD`, with `QUAD` a
quarter cycle (250 ns) behind. `NSEL`, the RAM's A0, is `QUAD` passed through
four spare U10 buffers. RAM A1-A8 are CPU A0-A7 and RAM A9 is CPU A9.

* **Read:** the low nibble is read while PHI2 is low and latched in U11 as
  `NSEL` rises, in the middle of PHI2 high. The high nibble then passes through
  U10. The read drivers are enabled by the CPU's PHI1 output, so the data stays
  driven until just after PHI2 falls.
* **Write:** there are two `/WE` pulses while PHI2 is high: D0-D3, then D4-D7
  through U8. `NSEL` moves between them, after the first pulse has ended.

```
U4:  J1 = /QUAD   K1 = QUAD    Q1 = PHI0
     J2 = PHI0    K2 = /PHI0   Q2 = QUAD
U7 first half (enabled while PHI1 is low; B A = A15 R/W):
     Y1 = /RDRAM    Y3 = /ROMOE
U7 second half (enabled while R/W is low; B A = PHI0 CLK4):
     Y3 = /WE
```

### RAM read timing

Ideal edges except the `NSEL` delay. One column is 25 ns.

```
             |  qtr 1  |  qtr 2  |  qtr 3  |  qtr 4  |
ns           0         250       500       750       1000

CLK4         _____/‾‾‾‾\____/‾‾‾‾\____/‾‾‾‾\____/‾‾‾‾\____
PHI0, PHI2   ____________________/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\____
PHI1         ‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\___________________/‾‾‾‾
QUAD         ‾‾‾‾‾‾‾‾‾‾\___________________/‾‾‾‾‾‾‾‾‾‾‾‾‾‾
NSEL (A0)    ‾‾‾‾‾‾‾‾‾‾‾‾\___________________/‾‾‾‾‾‾‾‾‾‾‾‾
A0-A15       ------<               address               >
/RDRAM       ‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\___________________/‾‾‾‾
2148 I/O     ---------------<      low       >--< high>---
U11 latch                                    ^ low nibble captured
D0-D3        ---------------------------------<  U11  >---
D4-D7        -----------------------------------< U10 >---
6502 reads                                           ^
/WE          ‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾
```

### RAM write timing

```
             |  qtr 1  |  qtr 2  |  qtr 3  |  qtr 4  |
ns           0         250       500       750       1000

CLK4         _____/‾‾‾‾\____/‾‾‾‾\____/‾‾‾‾\____/‾‾‾‾\____
PHI0, PHI2   ____________________/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\____
PHI1         ‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\___________________/‾‾‾‾
QUAD         ‾‾‾‾‾‾‾‾‾‾\___________________/‾‾‾‾‾‾‾‾‾‾‾‾‾‾
NSEL (A0)    ‾‾‾‾‾‾‾‾‾‾‾‾\___________________/‾‾‾‾‾‾‾‾‾‾‾‾
A0-A15       ------<               address               >
R/W          ‾‾‾‾‾‾\______________________________________
D0-D7        ------------------------< CPU write data >---
/WE          ‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\____/‾‾‾‾\____/‾‾‾‾
2148 I/O     -------------------------<low >----<high>----
```

### Memory map

| Address | Device |
|---|---|
| $0000-$7FFF | 512 bytes RAM. A8 and A10-A14 are ignored, repeats every 1K |
| $8000-$FFFF | 2716, repeats every 2K (image built for $F800-$FFFF). Writes do nothing |

### RAM speed calculation

The tight path is the high nibble read, from `NSEL` rising to PHI2 falling.

| Term | ns |
|---|---|
| Last quarter of the cycle | 250 |
| less 74LS76A delay, max | -20 |
| less four 74LS244 delays to A0, max | -72 |
| less 74LS244 delay to the data bus, max | -18 |
| less 6502A read data set-up | -50 |
| **Available for RAM access** | **90** |

So 70 ns fits and 100 ns does not, which rules out the 2114. A 1 MHz 6502 does not
work either: with its limits this budget falls to 40 ns, and in simulation every
RAM write fails the data set-up time. All of this is at full speed; a slower
oscillator changes it (below).

### Serial port

9600 baud, 8N1, half duplex, with no port chip.

* **Receive:** RXD goes to `/IRQ` and nowhere else. The driver reads its level by
  opening an interrupt window (`SEC`, `CLI`, `NOP`, `SEI`): if RXD is low the
  6502 takes an interrupt, and the handler clears the carry. The VCF Midwest 12
  badge uses the same technique. In simulation it accepts a sender 3 % fast or
  slow and ignores 8 us noise pulses.
* **Transmit:** TXD is A13 through R4 and C15. The driver runs at $F8xx, where
  A13 is high. To send a 0 it spends the bit time in the mirror at $D8xx, where
  A13 is low.

What follows from that:

* A13 also moves during normal running; zero page and stack accesses pull it low
  briefly. R4 and C15 smooth this out. In simulation the idle level stayed above
  half of the high level.
* Code running from RAM holds TXD low. BASIC is not affected; your own machine
  code would be.
* The adapter on J2 needs a high impedance input (CMOS or USB serial). The 10k
  resistor cannot drive a TTL or 1488 input.

### CPU options for version 2

A 6502A can be hard to find. Other choices, all checked in simulation only:

| CPU | Changes to the board | CPU clock | Serial | Timing simulation |
|---|---|---|---|---|
| A 6502A of any make (MCS6502A, SY6502A, R6502AP, UM6502A) or a 6502B | none | 1 MHz | 9600 | passes, with MOS 6502A limits |
| 1 MHz NMOS 6502 | 2 MHz oscillator, C15 4n7 | 500 kHz | 4800 | passes |
| Rockwell R65C02, 2 MHz or faster | none | 1 MHz | 9600 | passes, but see the two points below |
| WDC W65C02S | not suitable as drawn | | | fails |

#### 1 MHz 6502 at half speed

Fit a 2 MHz oscillator as X1, the same part version 1 uses. The 6502 then has
twice as long for everything.

* The same ROM works. Serial timing is counted in CPU cycles, so the port runs at
  4800 baud instead of 9600.
* Change C15 to 4n7, so that the TXD filter behaves as it does at full speed.
* The demo takes about 11 minutes.
* The MOS data sheet gives 50 kHz as the minimum clock frequency.
* The RAM can be slow too: **a 2114AL-3 also passes every corner**. Version 1's
  CPU, RAM and oscillator then run on version 2's five TTL chips, with no clock
  stretching, at half the speed.

The schematic shows the full speed values. Run `python3 sim/sim.py half` in
`hardware_2148/` for the sweep.

#### R65C02

Same pinout and TTL logic levels, and the firmware tests pass on a 65C02 CPU
model. Its data sheet does not guarantee two things
(`python3 sim/sim.py cmos` shows both):

* PHI1 may rise up to 20 ns before PHI2 falls. The read buffers then let go
  early and stray bus capacitance has to hold the data.
* Its PHI2 output must lag its clock input a little, or the address can change
  before the second write pulse ends. With a 20 ns lag it passes; the data sheet
  gives no minimum.

Serial receive relies on `CLI` taking effect one instruction late. I expect CMOS
parts to behave as NMOS ones do here, but have not confirmed it, so try receive
first. A CMOS CPU is also later than the late 1970s.

#### W65C02S

The 65C02 still made today, but **not a drop-in part**. Pin changes, the same on
both boards:

| CPU pin | W65C02S signal | On these boards | Change to |
|---|---|---|---|
| 1 | VPB, an output | wired to ground | disconnect from ground, leave open |
| 36 | BE, an input | not connected | wire to +5 V |
| 2 | RDY, input and output | shares R2 with pins 6, 38 and U4 | its own 3k3 to +5 V |

* Pin 1 left as it is shorts an output to ground. Other CPUs have ground on this
  pin, so fit a link if one board is to take both.
* Pin 36 can stay wired to +5 V for other CPUs, which leave it unconnected.
* Pin 2 matters because `WAI` pulls RDY low, which on the shared wire would also
  pull U4 inputs low and upset the clock.

The schematics do not include these changes, and they are not enough on their
own:

* The part asks for 3.5 V as a high on the data bus and 4.6 V on clock, IRQ and
  reset. LS TTL, the 2716 and the RAM do not guarantee that.
* Version 2 times its read buffers from PHI1 (pin 3), and WDC no longer specifies
  or tests that output's delay.
* Version 2 in simulation: with worst case gate delays the second write pulse
  ends too late. Version 1 has not been simulated with this CPU.

## Firmware

Both versions run the same interpreter and demo. Each has its own firmware
folder with the same layout, and the images are **not interchangeable**: the
serial driver, RAM layout and test ROM differ.

```
cd firmware   # or firmware_2148
make          # pbasic.bin, test.bin and that version's rom_init.vh
make test     # needs py65 (pip install py65) and Icarus Verilog
```

`make` needs a C compiler, curl and python3: it fetches the `asm65c02` assembler from
[65c02-Tiny-BASIC](https://github.com/VinCBR900/65c02-Tiny-BASIC) once.
Burn `pbasic.bin` or `test.bin` into the 2716.

### pBASIC

pBASIC is PicoBASIC6502 v2.1 by Vincent Crabtree, with a board build on top.

| Item | |
|---|---|
| Statements | `<var>=<expr>`, `ASK`, `END`, `GOTO`, `IF`, `PRINT`, `WR`, `LIST`, `NEW`, `RUN` (2 letters are enough) |
| Arithmetic | `+ - * /`, signed 16 bit, strictly left to right, use brackets |
| Tests | `<` and `=` only, `IF <expr> <statement>` |
| Case | capitals, except inside printed strings |
| Errors | `!1` no such line, `!2` divide by 0, `!4` bad variable, `!5` line edit |

Limits on both boards:

* 352 bytes of program store. Running out is **not** checked.
* 40 characters per line, no backspace (press Enter and type it again).
* Ctrl-C stops a program. While it prints without pause, repeat Ctrl-C.
* Keep brackets to 4 levels. Much deeper overflows the small stack without any
  error message, and the board then needs a reset.
* Reset reloads the demo, so your program is lost.
* The full list is in the header of `pBASIC65c02.asm`.

Changes from upstream v2.1 are listed in the same header. One is a bug fix:
`ASK` inside a running program ended with `!4`.

### Memory use

| RAM | Version 1 | Version 2 |
|---|---|---|
| zero page variables | $00-$6C | $00-$6D |
| hardware stack (the demo uses 29 bytes) | $6D-$9F, 51 bytes | $6E-$9F, 50 bytes |
| program store (the demo takes 287) | $01A0-$02FF, 352 bytes | the same |

The ROM holds the 1 KB interpreter at $FC00 and the serial driver, loader and
demo at $F800.

### ROM size

| Part (bytes) | Version 1 | Version 2 |
|---|---|---|
| Interpreter and vectors, $FC00 (19 free) | 1005 | 1005 |
| Serial driver, $F800 | 145 | 169 |
| Demo loader and Ctrl-C handler | 55 | 55 |
| Demo program | 287 | 287 |
| **Total** | **1492** | **1516** |

### Demo

The Mandelbrot lines of the upstream showcase, shortened to 2-letter keywords.
The fixed point scale is 32, not 64: at 64 the squares overflow 16 bits and part
of the picture is noise. A real board should take about 6 minutes to draw it.

## Verilog models

`board.v` wires one module per TTL, RAM and ROM chip the same way as the
schematic, and each chip model is in its own file. `clk` is the board's
oscillator (2 MHz or 4 MHz). The CPU is Arlet Ottens' `cpu6502` core with one
line changed, clocked once per CPU cycle through `RDY`.

`serial_bridge.v` turns the 8bitworkshop keyboard into serial frames on RXD and
decodes TXD for the screen, so **the same ROM image** runs in the model and on
the board. Version 2 also has `rc_filter.v`, a model of R4 and C15.

The models have no gate delays, and version 2 leaves out the A0 delay buffers.
They check logic and clock counts, not timing margins; the `sim/` folders do the
timing.

## Verification

| Check | Version 1 | Version 2 |
|---|---|---|
| KiCad netlist from the schematic matches `design.py` | 47 of 47 nets | 45 of 45 nets |
| `verify.py`: test ROM passes, injected RAM faults caught | 28 of 28 | 28 of 28 |
| `test_basic.py --full`: boot, demo, editing, `ASK`, Ctrl-C, paste, baud tolerance, Mandelbrot | pass | pass |
| `test_board.py`: instructions matching the firmware model clock for clock | 100,334 | 100,616 |
| Verilator `--lint-only` with 8bitworkshop's options | no warnings | no warnings |
| 8bitworkshop's compiler and simulator, run from Node | draws the demo | draws the demo |

Timing sweeps, delay-annotated netlists, clock high time 45/50/55 % (corners
passed). Columns: all gates typ, max or typ/3; each edge random, typ to max;
random, typ/2 to max.

| Version | RAM | fixed | typ..max | typ/2..max |
|---|---|---|---|---|
| 1 | 2114, 150 ns | 162/162 | 54/54 | 54/54 |
| 1 | 2114, 200 ns | 135/162 | 45/54 | 43/54 |
| 1 | 2114, 300 ns | 42/162 | 6/54 | 6/54 |
| 2 | 2148H, 45, 55 or 70 ns | 162/162 | 54/54 | 54/54 |
| 2 | 2114, 100 ns | 135/162 | 18/54 | 9/54 |
| 2 | 2114, 150 ns | 8/162 | 0/54 | 0/54 |

With a 40 % or 60 % clock, version 1 at 150 ns and version 2 at 70 ns also pass
every corner.

Version 2 at half speed, with a 1 MHz 6502's limits, passes every corner
(162/162, 54/54, 54/54) with 2148H 45, 55 and 70 ns and 2114 100 and 150 ns.

## Building and bring-up

    cd hardware                  # or hardware_2148
    python3 build.py             # KiCad files and netlist (needs KiCad 7)
    python3 sim/sim.py quick     # or without "quick" for the full sweep

1. Hold reset and check PHI0 (U4 pin 15) is a 1 MHz square wave (500 kHz for
   version 2 at half speed).
2. Burn that version's `test.bin` into the 2716 and release reset. The CPU ends
   in a tight loop; read A10, A9, A8 at 2716 pins 19, 22, 23:

| A10 A9 A8 | Meaning |
|---|---|
| 1 0 1 | pass, sends `PASS` on serial and echoes what you type |
| 0 1 0 | RAM pattern test failed |
| 0 1 1 | stack or BRK failed |
| 1 1 0 | code run from RAM failed |

3. Burn `pbasic.bin`. The banner is `pBASIC2.1` at 9600 8N1 (4800 at half
   speed).

## Risks to check on the bench

### Version 1

1. **The stretched CPU clock is outside the data sheet.** A RAM write holds
   PHI0 high for 1000 ns, and the MOS data sheet of 1985 gives 460 to 520 ns at
   1 MHz. I expect it to work: an NMOS 6502 loses its registers only when the
   clock is far slower, below about 100 kHz
   ([Wilson Mines](https://wilsonminesco.com/6502primer/ClkGen.html)), and the
   BBC Micro [stretches its 6502's clock](https://beebwiki.mdfs.net/Cycle_stretching).
   Simulation cannot show it. If writes
   fail, a CMOS 65C02, which is designed to have
   its clock held, can be used. (Note WDC W65C02S is not a drop-in part: see its
   [pin changes and other limits](#w65c02s).) Version 1.3 in `archive/` keeps a standard clock using an extra Address latch, a tighter write margin, but has no serial port yet.
2. **End of each write.** `/WE` must rise before `NSEL` changes. The smallest
   simulated margin is 4 ns and datasheets do not guarantee it. Check U3 pin 10
   against pin 5.
3. **Bus contention** on RD0-RD3, briefly at each `/WE` edge.
4. TXD is undefined from power-on until the firmware sets it, so the terminal
   may show one stray character.

### Version 2

1. **Serial transmit on A13** is checked in simulation only, with a simple model
   of R4 and C15. Check TXD on a scope while the demo runs. If it is not clean,
   a latch clocked from the spare U7 output (pin 6, writes to ROM space) would
   replace it, at the cost of one more chip and a changed driver. I have not
   simulated that.
2. **End of the first write pulse.** `/WE` must rise before `NSEL` changes, and
   only the delay of four buffers ensures it. The smallest simulated margin in
   the quick check is 10 ns (the RAM needs 5). Check U3 pin 10 against pin 5.
3. **High nibble read** has the least spare time at full speed. Use a 2148H of
   70 ns or faster.
4. **Bus contention** on RD0-RD3, briefly at each `/WE` edge.

## Limits of this work

* No real hardware builds - The timing simulations use my own delay models and a
  bus-level 6502 model.
* 74LS10, 74LS139 and 74LS244 delays are the usual LS figures, not checked
  against a datasheet.
* The 2148H figures come from the Synertek SY2148H data sheet, not Intel's.
* KiCad ERC has not been run. Footprint names are filled in but not checked.

## Data sheets

* [Synertek 1981 data catalog (SY2148H)](https://deramp.com/downloads/mfe_archive/050-Component%20Specifications/Synertek/1981%20synertek%20data%20catalog.pdf)
* [Rockwell R65C02](https://dn790000.ca.archive.org/0/items/65C02_Datasheet/65C02_Datasheet_text.pdf)
* [WDC W65C02S](https://westerndesigncenter.com/wdc/documentation/w65c02s.pdf) and
  [AN-002, replacing other 6502s](https://westerndesigncenter.com/wdc/AN-002_W65C02S_Replacements.php)
* [MOS 6500 family, November 1985](https://git.applefritter.com/6502/EightBit/raw/commit/9a5f9ccd1a7c85d39e50aff255b657f9f3e72b98/M6502/documentation/mos_6500_mpu_nov_1985.pdf)
* [Intel 2114A (military)](https://pccomponents.com/datasheets/INTEL-MD2114AL4B.pdf)
* [TI SN74LS173A](https://www.ti.com/lit/gpn/sn74ls173a)
* [74LS138](https://www.cse.sc.edu/~mgv/csce211sp09/hw/74LS138_datasheet.pdf)
* [SN74LS257B](https://www.da.isy.liu.se/vanheden/pdf/sn74ls257.pdf)
* [DM54LS27](https://pccomponents.com/datasheets/NATIO-DM54LS27J883B.pdf)

## Credits and licences

Everything not listed here is Copyright (c) 2026 Vincent Crabtree under the
[MIT License](LICENSE).

| File or part | From | Licence |
|---|---|---|
| `firmware*/pBASIC65c02.asm`, `demo.asm` | [65c02-Tiny-BASIC](https://github.com/VinCBR900/65c02-Tiny-BASIC), (c) V Crabtree | MIT |
| `verilog*/cpu6502.v` | [verilog-6502](https://github.com/Arlet/verilog-6502), (c) Arlet Ottens | his own notice, in the file |
| `verilog*/hvsync_generator.v`, `font_cp437_8x8.v` | [8bitworkshop](https://github.com/sehugg/8bitworkshop) examples, Steven Hugg, via [mango_one](https://github.com/VinCBR900/mango_one) | CC0 1.0 |
| `verilog*/signetics_term.v` | adapted from [sehugg/mango_one](https://github.com/sehugg/mango_one) via [mango_one](https://github.com/VinCBR900/mango_one) | original CC0 1.0 |
| Receive by interrupt only (the technique; the code in `firmware_2148/serial.asm` is new) | VCF Midwest 12 badge serial driver: hardware Lee Hart, software Daryl Rictor | theirs is non-commercial; none of it is copied |
| Library symbols in the schematic | [KiCad libraries](https://gitlab.com/kicad/libraries/kicad-symbols) | CC BY-SA 4.0 with design exception |

## History

* 2027-01-01: CPU options for version 2 (6502A is hard to find): a half speed
  mode for 1 MHz parts, and notes on the 65C02.
* 2027-01-01: version 2 added (2148H, 6502A, 5 TTL packages) alongside
  version 1.
* 2026-12-30/31: 8 TTL packages (was 9) now with serial port and address
  decoding. JK flip-flops drive the clock and nibble select, RAM writes
  stretched to 1.5 us to remove address latch; A8 dropped from SRAM. Firmware and Verilog computer added.
* 2026-12-28/29: first PoC test design, in `archive/`.
