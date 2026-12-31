"""
File    : design.py
Version : 2.1
Copyright (c) 2026 Vincent Crabtree.  MIT License, see LICENSE.
https://github.com/VinCBR900/Nibble6502
Purpose : Single source of truth for the nibble6502 PoC netlist
          (1 MHz 6502, one 2114 used as 512 x 8, 2716 system ROM,
          bit-banged serial port).
Usage   : imported by build.py and sim/sim.py; "python3 design.py" prints a
          summary.
History : 1.0  2026-12-28  First release.
          1.1  2026-12-29  Address latch now held only for writes
                           (LEA = P NAND PEND); A8 moved to LS75 latch 3.
          1.2  2026-12-29  Each decoupling capacitor names its IC.  No
                           netlist change.
          1.3  2026-12-29  PHI0 taken from the divider's inverted output
                           through the spare inverter U5F.
          2.0  2026-12-30  New architecture.  RAM write cycles are stretched
                           to 1.5 us, so the address and data latches are
                           gone.  74LS76A replaces the 74LS74 and the clock
                           inverter.  CPU A8 is not decoded by the RAM, so
                           zero page and stack share 256 bytes.  74LS138
                           decodes RAM read, ROM and a new serial port
                           (RXD on D7 and /IRQ, TXD from D0).  Eight TTL ICs.
          2.1  2026-12-31  Copyright, licence and repository URL added.
"""

VCC, GND = "+5V", "GND"
NC = None                      # pin deliberately left unconnected


def part(value, lib, pins, note=""):
    """
    Purpose : Build one component record.
    Inputs  : value (str), lib (KiCad "Library:Symbol"),
              pins (dict pin-number -> net name or NC), note (str).
    Outputs : dict describing the part.
    Clobbers: nothing.
    """
    return {"value": value, "lib": lib, "pins": pins, "note": note}


def addr(pins):
    """
    Purpose : Expand a list of pin numbers into nets A0, A1, ...
    Inputs  : pins (list of pin numbers, A0 first).
    Outputs : dict pin -> "An".
    Clobbers: nothing.
    """
    return {p: f"A{i}" for i, p in enumerate(pins)}


PARTS = {
    "X1": part("2MHz TTL osc", "Oscillator:CXO_DIP14",
               {1: NC, 7: GND, 8: "CLK2", 14: VCC}, "System clock"),

    "U1": part("MCS6502", "nibble:6502", {
        1: GND, 2: "PU", 3: NC, 4: "RXD", 5: NC, 6: "PU", 7: NC, 8: VCC,
        **addr([9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20,
                22, 23, 24, 25]),
        20: NC, 22: NC, 23: NC,                  # A11-A13 unused
        21: GND,
        33: "D0", 32: "D1", 31: "D2", 30: "D3",
        29: "D4", 28: "D5", 27: "D6", 26: "D7",
        34: "RW", 35: NC, 36: NC, 37: "PHI0", 38: "PU", 39: "PHI2",
        40: "RES_N"}, "CPU"),

    "U2": part("2716", "nibble:2716", {
        **{p: f"A{i}" for i, p in enumerate([8, 7, 6, 5, 4, 3, 2, 1,
                                             23, 22, 19])},
        9: "D0", 10: "D1", 11: "D2", 13: "D3",
        14: "D4", 15: "D5", 16: "D6", 17: "D7",
        18: GND, 20: "ROMOE_N", 21: VCC, 24: VCC, 12: GND},
        "System ROM $F800-$FFFF"),

    # 2114 A0 = nibble select; A1..A8 = CPU A0..A7; A9 = CPU A9 (A8 unused)
    "U3": part("2114AL-3", "nibble:2114", {
        5: "NSEL", 6: "A0", 7: "A1", 4: "A2", 3: "A3", 2: "A4",
        1: "A5", 17: "A6", 16: "A7", 15: "A9",
        14: "RD0", 13: "RD1", 12: "RD2", 11: "RD3",
        8: GND, 10: "WE_N", 9: GND, 18: VCC}, "RAM 512 x 8 (as 1K x 4)"),

    # FF1 makes PHI0 (J=K=HOLD_N); FF2 makes NSEL, the 2114 nibble select
    "U4": part("74LS76A", "74xx:74LS76", {
        1: "CKF", 2: "PU", 3: "PU", 4: "HOLD_N", 16: "HOLD_N",
        15: "PHI0", 14: "PHI0_N",
        6: "CKF", 7: "RDRAM_N", 8: "PHI0", 9: "WP", 12: "PU",
        11: "NSEL", 10: "NSEL_N",
        5: VCC, 13: GND}, "PHI0 and nibble select"),

    # gate 1 decodes a RAM write; gates 2 and 3 delay the flip-flop clock
    "U5": part("74LS27", "74xx:74LS27", {
        1: "A15", 2: "RW", 13: "PHI0_N", 12: "WP",
        3: "CLK2", 4: "CLK2", 5: "CLK2", 6: "CKD",
        9: "CKD", 10: "CKD", 11: "CKD", 8: "CKF",
        7: GND, 14: VCC}, "Write decode, clock delay"),

    "U6": part("74LS10", "74xx:74LS10", {
        1: "WP", 2: "NSEL_N", 13: "WP", 12: "HOLD_N",
        3: "WP", 4: "CLK2", 5: "CLK2", 6: "WE_N",
        9: GND, 10: GND, 11: GND, 8: NC,
        7: GND, 14: VCC}, "Write stretch, /WE"),

    # enabled while PHI2 is high; C B A = A15 A14 R/W
    "U7": part("74LS138", "74xx:74LS138", {
        1: "RW", 2: "A14", 3: "A15", 4: GND, 5: GND, 6: "PHI2",
        15: NC, 14: "RDRAM_N", 13: NC, 12: NC, 11: "IOWR_N", 10: "IORD_N",
        9: NC, 7: "ROMOE_N", 8: GND, 16: VCC}, "Address decode"),

    "U8": part("74LS257", "74xx:74LS257", {
        1: "NSEL", 15: "WE_N",
        2: "D0", 3: "D4", 4: "RD0", 5: "D1", 6: "D5", 7: "RD1",
        11: "D2", 10: "D6", 9: "RD2", 14: "D3", 13: "D7", 12: "RD3",
        8: GND, 16: VCC}, "Write nibble multiplexer"),

    # one bit used: D0 is latched when the CPU writes $8000
    "U9": part("74LS173", "74xx:74LS173", {
        1: GND, 2: GND, 7: "CKD", 9: "IOWR_N", 10: GND, 15: GND,
        14: "D0", 13: GND, 12: GND, 11: GND,
        3: "TXD", 4: NC, 5: NC, 6: NC,
        8: GND, 16: VCC}, "Serial transmit bit"),

    # half 1: high nibble of a RAM read; half 2: serial RXD onto D7
    "U10": part("74LS244", "74xx:74LS244", {
        1: "RDRAM_N",
        2: "RD0", 18: "D4", 4: "RD1", 16: "D5",
        6: "RD2", 14: "D6", 8: "RD3", 12: "D7",
        19: "IORD_N",
        11: GND, 9: NC, 13: GND, 7: NC, 15: GND, 5: NC, 17: "RXD", 3: "D7",
        10: GND, 20: VCC}, "High nibble read, serial in"),

    "U11": part("74LS173", "74xx:74LS173", {
        1: "RDRAM_N", 2: "RDRAM_N", 7: "PHI2", 9: GND, 10: GND, 15: GND,
        14: "RD0", 13: "RD1", 12: "RD2", 11: "RD3",
        3: "D0", 4: "D1", 5: "D2", 6: "D3",
        8: GND, 16: VCC}, "Low nibble read latch"),

    "R1": part("4k7", "Device:R", {1: VCC, 2: "RES_N"}, "Reset pull-up"),
    "R2": part("3k3", "Device:R", {1: VCC, 2: "PU"}, "Inactive-input pull-up"),
    "R3": part("10k", "Device:R", {1: VCC, 2: "RXD"}, "RXD idle pull-up"),
    "C1": part("10uF", "Device:C_Polarized", {1: "RES_N", 2: GND},
               "Power-on reset"),
    "SW1": part("RESET", "Switch:SW_Push", {1: "RES_N", 2: GND}),
    "J1": part("5V IN", "Connector_Generic:Conn_01x02", {1: VCC, 2: GND}),
    "J2": part("SERIAL TTL", "Connector_Generic:Conn_01x03",
               {1: GND, 2: "TXD", 3: "RXD"}, "GND, TXD out, RXD in"),
    "C2": part("47uF", "Device:C_Polarized", {1: VCC, 2: GND}, "Bulk"),
}

# one 100nF per IC: C3..C14, in this order
DECOUPLED = ("X1", "U1", "U2", "U3", "U4", "U5", "U6", "U7", "U8", "U9",
             "U10", "U11")
for _i, _ref in enumerate(DECOUPLED):
    PARTS[f"C{_i + 3}"] = part("100nF", "Device:C", {1: VCC, 2: GND},
                               f"Decoupling for {_ref}")


def nets():
    """
    Purpose : Invert PARTS into a net list.
    Inputs  : none (reads PARTS).
    Outputs : dict net -> list of (ref, pin), sorted.
    Clobbers: nothing.
    """
    out = {}
    for ref, p in PARTS.items():
        for pin, net in p["pins"].items():
            if net is not NC:
                out.setdefault(net, []).append((ref, pin))
    return {n: sorted(v) for n, v in sorted(out.items())}


if __name__ == "__main__":
    n = nets()
    print(len(PARTS), "parts,", len(n), "nets")
    print("single-pin nets:", [k for k, v in n.items() if len(v) < 2])
