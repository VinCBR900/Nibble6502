# nibble6502

Version 1.3 (design), 2026-12-29

A 1 MHz NMOS 6502 proof-of-concept board whose only RAM is **one 2114 (1K x 4)**,
used as 512 bytes. Each 6502 RAM access is two 2114 accesses. System ROM is a
2716.

**Required RAM grade: 150 ns (2114AL-3 or faster). A 200, 300 or 450 ns part
will not work.**

## Files

| File | What it is |
|---|---|
| `design.py` | The netlist. Edit this; everything below `kicad/` is generated |
| `netlist.txt` | Readable parts list and netlist |
| `kicad/nibble6502.kicad_pro`, `.kicad_sch` | KiCad 7 project and schematic |
| `kicad/nibble6502.net`, `.pdf` | KiCad netlist export and schematic plot |
| `kicad/nibble.kicad_sym`, `sym-lib-table` | 6502, 2716 and 2114 symbols |
| `build.py` | Regenerates `kicad/` and `netlist.txt`, then checks them |
| `rom/test.asm`, `test.bin` | Self-test ROM image for the 2716 |
| `rom/verify.py` | Runs the ROM on an emulator with injected RAM faults |
| `sim/models.v`, `sim.py` | Delay-annotated timing simulation of the netlist |
| `archive/` | Earlier versions, for comparison only |

## Architecture

The 2 MHz clock's two edges cut each 1 us CPU cycle into four 250 ns quarters.

* U4 FF1 divides 2 MHz by 2. PHI0 to the CPU is its /Q output through U5F.
* U4 FF2 copies FF1's Q on the falling clock edge, giving **P**.
* **NSEL** (2114 A0) is PHI2 buffered: low nibble while PHI2 is low, high
  nibble while it is high. 2114 A1-A9 are CPU A0-A8.

| Quarter | PHI2 | P | Read cycle | Write cycle |
|---|---|---|---|---|
| 1 | low | 1 | CPU address settling | (previous write's low nibble) |
| 2 | low | 0 | 2114 reads low nibble; U11 latches it as PHI2 rises | write flag set up |
| 3 | high | 0 | 2114 reads high nibble | CPU data becomes valid |
| 4 | high | 1 | U10 passes high nibble; CPU samples both | high nibble written; U12 latches low nibble as PHI2 falls |
| next 1 | low | 1 | | low nibble written |

A write finishes in quarter 1 of the following cycle: the 6502 only guarantees
write data 200 ns after PHI2 rises, so its own cycle has one clean quarter for
writing, not two.

### Parts

| Ref | Part | Job |
|---|---|---|
| X1 | 2 MHz TTL oscillator | clock |
| U1, U2, U3 | 6502, 2716, 2114AL-3 | CPU, ROM, RAM |
| U4 | 74LS74 | clock phases |
| U5 | 74LS04 | inverters |
| U6, U7 | 74LS00, 74LS10 | strobe decode |
| U8, U9 | 74LS373, 74LS75 | latch A0-A8 and the write flag |
| U10 | 74LS244 | high nibble, both directions |
| U11 | 74LS173 | low nibble, read |
| U12 | 74LS173 | low nibble, write |

### Strobes

PEND means "this is a RAM write" and is held while P = 1.

    PEND     = /A15 . /RW            (latched by U9)
    /WE      = NAND(PEND, P, NAND(NSEL, CLK2))    gap while the nibble changes
    /OEW     = NAND(PEND, P, NSEL)                U10 write half
    /RDRAM   = NAND(/A15, RW, PHI2)               U10 read half, U11 outputs
    LE(addr) = NAND(P, PEND)                      address held only for writes
    U11 clock = PHI2 rising       U12 clock = PHI2 falling
    U12 drives the RAM pins when /WE and NSEL are both low
    2716 /CE = /A15, /OE = NOT RW        2114 /CS = ground

### Memory map

| Address | Device |
|---|---|
| $0000-$7FFF | 512 bytes RAM, mirrored (zero page $00-$FF, stack $100-$1FF) |
| $8000-$FFFF | 2K ROM, mirrored (vectors in the top copy) |

## RAM speed calculation

The tight path is the **low-nibble read**, which must finish while PHI2 is low.

| Term | ns |
|---|---|
| PHI2 low time, short case (see below) | 504 |
| less 6502 address set-up, TADS max | -300 |
| less A8 latch D to Q, 74LS75 max (A0-A7 are faster) | -27 |
| less 74LS173 data set-up | -17 |
| **Available for RAM access** | **160** |

So tA must be 160 ns or less: fit **150 ns**.

PHI2 low = 500 ns, plus PHI0's rise delay minus its fall delay (34 - 40 ns),
plus at least 10 ns from the CPU (datasheet: PWH PHI2 = PWH PHI0 less 10 to
40 ns). The 34 ns is a typical figure: LS datasheets give no minimum delays.
PHI0 is taken from /Q through an inverter to make this work; taken from Q
directly, the window can fall to 139 ns.

Other paths:

* **Low-nibble write:** the 2114 is driving its pins when /WE falls, so the
  pulse must cover tOTW 40 + tDW 90 = 130 ns. Simulated minimum: 135 ns.
* **High-nibble read and write:** ample.
* **ROM:** about 600 ns available for a 450 ns 2716.

The oscillator should be 45-55 % duty. Aim for 50 %.

## Verification

* `build.py`: the netlist KiCad exports from the schematic matches `design.py`
  on all 57 nets.
* `rom/verify.py`: the ROM passes, and its RAM test catches all 36 injected
  stuck data, address and nibble-select faults.
* `sim/sim.py`, clock duty 45/50/55 %, CPU address delay 100/200/300 ns, CPU
  clock lag 0/30/60 ns, two PHI2 rise delays:

| 2114 | all gates typ, max, or typ/3 | each edge random, typ to max | random, typ/2 to max |
|---|---|---|---|
| 150 ns | 162/162 | 48/54 | 8/54 |
| 200 ns | 36/162 | 0/54 | 0/54 |
| 300 ns | 0/162 | 0/54 | 0/54 |
| 450 ns | 0/162 | 0/54 | 0/54 |

With a 40/60 % clock the 150 ns part passes 93/108.

## Risks to check on the bench

1. **End of the low-nibble write.** /WE must rise before the latched address
   moves. /WE is one gate after P falls; the address is a gate plus a latch.
   The margin is about 20 ns typical, but is not guaranteed by the datasheets.
   This causes most of the typ/2-to-max failures (40 of the 46). Check U3 pin
   10 against pins 6 and 7: /WE must rise first.
2. **Short low-nibble write.** The 6 typ-to-max failures are all at 45 % duty
   with 60 ns CPU clock lag. All pass at 50 and 55 %.
3. **Bus contention** on RD0-RD3: briefly at each RAM write, between the 2114
   turning off or on and U10/U12 driving.

## Limits of this work

* Nothing has been built. The simulation uses my own delay models and a
  bus-level 6502 model, not a cycle-accurate CPU. The ROM was run on an
  instruction-level emulator, not on the netlist.
* Delays for the 74LS00, 04, 10, 74, 75 and 244 are the usual LS figures and
  were not all checked against a datasheet; 74LS173A and 373, 2114A and 6502
  figures were.
* KiCad ERC has not been run. Footprint names are filled in but not checked.

## Building and bring-up

    python3 build.py                              # KiCad files and netlist
    cd rom && 64tass -b -o test.bin test.asm && python3 verify.py
    python3 sim/sim.py                            # about 10 minutes

First check PHI0 (1 MHz) and U4 pin 9 (P, a quarter cycle behind). Then run the
test ROM. It halts in a tight loop; read A10, A9, A8 at 2716 pins 19, 22, 23:

| A10 A9 A8 | Meaning |
|---|---|
| 1 0 1 | pass |
| 0 1 0 | RAM pattern test failed |
| 0 1 1 | stack or BRK failed |
| 1 1 0 | code run from RAM failed |

## Data sheets

* [MOS 6500 family, November 1985](https://git.applefritter.com/6502/EightBit/raw/commit/9a5f9ccd1a7c85d39e50aff255b657f9f3e72b98/M6502/documentation/mos_6500_mpu_nov_1985.pdf)
* [Intel 2114A (military)](https://pccomponents.com/datasheets/INTEL-MD2114AL4B.pdf)
* [TI SN74LS173A](https://www.ti.com/lit/gpn/sn74ls173a)
* [TI SN74LS373](https://dmf.unisalento.it/~panareo/Elettronica_Digitale/Data%20sheet/sn74ls373.pdf)
