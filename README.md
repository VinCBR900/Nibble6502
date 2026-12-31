# nibble6502

Version 2.1, 2026-12-31

Copyright (c) 2026 Vincent Crabtree. [MIT License](LICENSE), except the borrowed
files listed under [Credits](#credits-and-licences).
<https://github.com/VinCBR900/Nibble6502>

Based on the Acorn Electron concept but implemented with SRAM, this design is a 1 MHz NMOS 6502 computer whose only RAM is **one 2114 (1K x 4 SRAM)**, used as
512 bytes. Each 6502 RAM access is two 2114 accesses. A 2716 holds pBASIC, a
serial driver and a Mandelbrot demo. The repo has the KiCad hardware design and
a Verilog version of the same board that runs in 8bitworkshop.

**Requires 150 ns (2114AL-3) or faster - A 200, 300 or 450 ns part
will not work reliably.**

**Status: nothing has been built yet.** Everything here is checked in simulation.
RAM writes hold the CPU clock high for longer than the 6502 data sheet allows,
see [Risks](#risks-to-check-on-the-bench).

## Try it in 8bitworkshop

[Open the Verilog computer in 8bitworkshop](https://8bitworkshop.com/latest/?githubURL=https%3A%2F%2Fgithub.com%2FVinCBR900%2FNibble6502%2Ftree%2Fmain%2Fverilog&platform=verilog&file=nibble6502.v)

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
| `hardware/` | `design.py` (the netlist, edit this), `build.py`, `netlist.txt`, `kicad/` (project, schematic, PDF, netlist export), `sim/` (timing simulation) |
| `firmware/` | pBASIC, serial driver, demo and test ROM sources, built images, tests |
| `verilog/` | The same board in Verilog, one module per chip type |
| `archive/` | Versions 1.0 to 2.0, for comparison only |

## Hardware

### Parts

| Ref | Part | Job |
|---|---|---|
| X1 | 2 MHz TTL oscillator | clock |
| U1 | 6502 (1 MHz NMOS) | CPU |
| U2 | 2716 | ROM |
| U3 | 2114AL-3 | RAM |
| U4 | **74LS76A** dual JK | PHI0 and nibble select |
| U5 | 74LS27 | write decode, clock delay |
| U6 | 74LS10 | write stretch, /WE |
| U7 | 74LS138 | address decode |
| U8 | 74LS257 | write nibble multiplexer |
| U9 | 74LS173 | serial transmit bit |
| U10 | 74LS244 | high nibble read, serial receive |
| U11 | 74LS173 | low nibble read latch |
| J2 | 3 pins: 1 GND, 2 TXD, 3 RXD | serial, TTL levels |

U4 must be an edge-triggered **74LS76A**. The plain 7476 is pulse-triggered and
is not a substitute. The schematic is in `hardware/kicad/nibble6502.pdf`.

### How it works

The 2 MHz clock makes 500 ns slots. A read takes two slots (1 us). A RAM write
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

Address is valid at most 300 ns after PHI2 falls. CPU write data is valid at
most 200 ns after PHI2 rises.

### Memory map

| Address | Device |
|---|---|
| $0000-$3FFF | 512 bytes RAM. A8 is ignored, repeats every 1K |
| $4000-$7FFF | writes reach the RAM, reads return nothing |
| $8000-$BFFF | serial port: read D7 = RXD, write D0 = TXD |
| $C000-$FFFF | 2716, repeats every 2K (image built for $F800-$FFFF) |

Because A8 is not connected, page 1 is the same RAM as page 0, and page 3 the
same as page 2. This means page 0 is used for both ZP and stack. The stack grows down through the unused top of page 0, and
pages 2 and 3 give a second 256 bytes.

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

## Firmware

```
cd firmware
make          # pbasic.bin, test.bin and verilog/rom_init.vh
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

Limits on this board:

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

| RAM | Use |
|---|---|
| $00-$6C | zero page variables |
| $6D-$9F | hardware stack (51 bytes, 29 used by the demo) |
| $01A0-$02FF | program store, 352 bytes (the demo takes 287) |

The ROM holds the 1 KB interpreter at $FC00 (19 bytes free) and the serial
driver, loader and demo at $F800.

### ROM size

| Part | Bytes |
|---|---|
| Interpreter and vectors, $FC00 (19 free) | 1005 |
| Serial driver, $F800 | 145 |
| Demo loader and Ctrl-C handler | 55 |
| Demo program | 287 |
| **Total** | **1492** |

It does **not fit one 2758** (1K x 8). With no demo, no Ctrl-C and no line
length limit it would still be 106 bytes over.

**Two 2758s** would do, as the code already splits at $FC00. This is a
suggestion that has not been drawn or simulated:

* Burn bytes 0-1023 of `pbasic.bin` into the low part, 1024-2047 into the high.
* A0-A9, data and `/ROMOE` to both.
* Low part `/CE` = A10. High part `/CE` = not A10, from the spare 74LS10 gate
  (A10 to U6 pins 9, 10, 11; output pin 8).
* Pin 19 of each to ground (Intel 2758; check the data sheet for suffixed
  parts).

### Demo

The Mandelbrot lines of the upstream showcase, shortened to 2-letter keywords.
The fixed point scale is 32, not 64: at 64 the squares overflow 16 bits and part
of the picture is noise. A real board should take about 6 minutes to draw it.

## Verilog model

`verilog/board.v` wires one module per TTL, RAM and ROM chip the same way as the
schematic. `clk` is the 2 MHz oscillator. The CPU is Arlet Ottens' `cpu6502`
core with one line changed, clocked once per CPU cycle through `RDY`.

`serial_bridge.v` turns the 8bitworkshop keyboard into serial frames on RXD and
decodes TXD for the screen, so **the same ROM image** runs in the model and on
the board.

The model has no gate delays. It checks logic and clock counts, not timing
margins; `hardware/sim` does the timing.

## Verification

| Check | Result |
|---|---|
| `hardware/build.py` | KiCad's netlist from the schematic matches `design.py`, 47 of 47 nets |
| `hardware/sim/sim.py` | see table below |
| `firmware/verify.py` | test ROM passes and catches all 28 injected RAM faults |
| `firmware/test_basic.py --full` | boot, demo, editing, `ASK`, Ctrl-C, paste, baud tolerance, Mandelbrot picture all pass |
| `verilog/test/test_board.py` | 100,334 instructions match the firmware model clock for clock; typed commands work |
| Verilator `--lint-only -Wall` (8bitworkshop's options) | no warnings |
| 8bitworkshop's compiler and simulator, run from Node | boots, takes commands, draws the demo correctly |

It has **not** been tried in a web browser.

Timing sweep, delay-annotated netlist, clock high time 45/50/55 % (corners
passed):

| 2114 | all gates typ, max or typ/3 | each edge random, typ to max | random, typ/2 to max |
|---|---|---|---|
| 150 ns | 162/162 | 54/54 | 54/54 |
| 200 ns | 135/162 | 45/54 | 43/54 |
| 300 ns | 42/162 | 6/54 | 6/54 |
| 450 ns | 0/162 | 0/54 | 0/54 |

With a 40/60 % clock the 150 ns part passes every corner.

## Building and bring-up

    cd hardware
    python3 build.py             # KiCad files and netlist (needs KiCad 7)
    python3 sim/sim.py quick     # or without "quick" for the full sweep

1. Hold reset and check PHI0 (U4 pin 15) is a 1 MHz square wave.
2. Burn `test.bin` into the 2716 and release reset. The CPU ends in a tight
   loop; read A10, A9, A8 at 2716 pins 19, 22, 23:

| A10 A9 A8 | Meaning |
|---|---|
| 1 0 1 | pass, sends `PASS` on serial and echoes what you type |
| 0 1 0 | RAM pattern test failed |
| 0 1 1 | stack or BRK failed |
| 1 1 0 | code run from RAM failed |

3. Burn `pbasic.bin`. The banner is `pBASIC2.1` at 9600 8N1.

## Risks to check on the bench

1. **The stretched CPU clock is outside the data sheet.** A RAM write holds
   PHI0 high for 1000 ns, and the MOS data sheet of 1985 gives 460 to 520 ns at
   1 MHz. I expect it to work: an NMOS 6502 loses its registers only when the
   clock is far slower, below about 100 kHz
   ([Wilson Mines](https://wilsonminesco.com/6502primer/ClkGen.html)), and the
   BBC Micro [stretches its 6502's clock](https://beebwiki.mdfs.net/Cycle_stretching).
   No data sheet promises it, and the simulation cannot show it. If writes
   fail, try another make of CPU, or a CMOS 65C02, which is designed to have
   its clock held (a WDC W65C02S is not a drop-in part: leave pin 1 open and
   tie pin 36 high). Version 1.3 in `archive/` keeps a standard clock, at the
   cost of one more TTL package, a tighter write margin and no serial port.
2. **End of each write.** `/WE` must rise before `NSEL` changes. The smallest
   simulated margin is 4 ns and datasheets do not guarantee it. Check U3 pin 10
   against pin 5.
3. **Bus contention** on RD0-RD3, briefly at each `/WE` edge.
4. TXD is undefined from power-on until the firmware sets it, so the terminal
   may show one stray character.

## Limits of this work

* Nothing has been built. The timing simulation uses my own delay models and a
  bus-level 6502 model.
* 74LS10 and 74LS244 delays are the usual LS figures, not checked against a
  datasheet.
* KiCad ERC has not been run. Footprint names are filled in but not checked.

## Data sheets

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
| `firmware/pBASIC65c02.asm`, `demo.asm` | [65c02-Tiny-BASIC](https://github.com/VinCBR900/65c02-Tiny-BASIC), Vincent Crabtree | MIT |
| `verilog/cpu6502.v` | [verilog-6502](https://github.com/Arlet/verilog-6502), (C) Arlet Ottens | his own notice, in the file |
| `verilog/hvsync_generator.v`, `font_cp437_8x8.v` | [8bitworkshop](https://github.com/sehugg/8bitworkshop) examples, Steven Hugg, via [mango_one](https://github.com/VinCBR900/mango_one) | CC0 1.0 |
| `verilog/signetics_term.v` | adapted from [sehugg/mango_one](https://github.com/sehugg/mango_one) via [mango_one](https://github.com/VinCBR900/mango_one) | original CC0 1.0 |
| Library symbols in the schematic | [KiCad libraries](https://gitlab.com/kicad/libraries/kicad-symbols) | CC BY-SA 4.0 with design exception |

## History

* 2.1 (2026-12-31): copyright, licence and repository URL in the files,
  `LICENSE` at the top level. No change to the hardware or the ROM images.
* 2.0 (2026-12-30): 8 TTL packages, down from 9, with a serial port and address
  decoding added. JK flip-flops drive the clock and nibble select, RAM writes
  are stretched to 1.5 us so the address latch is gone, and A8 is dropped from
  the RAM. Firmware and Verilog computer added.
* 1.0 to 1.3 (2026-12-28 and 29): first design, in `archive/`.
