"""
File    : design.py
Version : 3.0
Copyright (c) 2026 Vincent Crabtree.  MIT License, see LICENSE.
https://github.com/VinCBR900/Nibble6502
Purpose : Single source of truth for the netlist of the second nibble6502
          board: 1 MHz on a 6502A, one 2148 used as 512 x 8, 2716 system ROM,
          serial port with no port chip (RXD is /IRQ, TXD is A13).
Usage   : imported by build.py and sim/sim.py; "python3 design.py" prints a
          summary.
History : 1.0 - 2.1  see hardware/design.py (the 2114 board).
          3.0  2027-01-01  2148 / 6502A board.  The RAM is fast enough to be
                           written twice in a normal cycle, so there is no
                           stretching.  4 MHz oscillator; the two halves of
                           the LS76A make PHI0 and, a quarter cycle later,
                           RAM address bit A0.  LS139 replaces the LS138 and
                           makes the write pulse; the read drivers are enabled
                           while the CPU's PHI1 output is low.  Half of the
                           LS244 delays A0.  No LS27, LS10 or serial latch.
                           Five TTL ICs.  Reference numbers match the 2114
                           board; U5, U6 and U9 are not used.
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
    "X1": part("4MHz TTL osc", "Oscillator:CXO_DIP14",
               {1: NC, 7: GND, 8: "CLK4", 14: VCC}, "System clock"),

    # A13 drives only the TXD filter; A11, A12, A14 and PHI2 are not used
    "U1": part("MCS6502A", "nibble:6502", {
        1: GND, 2: "PU", 3: "PHI1", 4: "RXD", 5: NC, 6: "PU", 7: NC, 8: VCC,
        **addr([9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20,
                22, 23, 24, 25]),
        20: NC, 22: NC, 24: NC,
        21: GND,
        33: "D0", 32: "D1", 31: "D2", 30: "D3",
        29: "D4", 28: "D5", 27: "D6", 26: "D7",
        34: "RW", 35: NC, 36: NC, 37: "PHI0", 38: "PU", 39: NC,
        40: "RES_N"}, "CPU"),

    "U2": part("2716", "nibble:2716", {
        **{p: f"A{i}" for i, p in enumerate([8, 7, 6, 5, 4, 3, 2, 1,
                                             23, 22, 19])},
        9: "D0", 10: "D1", 11: "D2", 13: "D3",
        14: "D4", 15: "D5", 16: "D6", 17: "D7",
        18: GND, 20: "ROMOE_N", 21: VCC, 24: VCC, 12: GND},
        "System ROM $F800-$FFFF"),

    # 2148 A0 = nibble select; A1..A8 = CPU A0..A7; A9 = CPU A9 (A8 unused)
    "U3": part("2148H", "nibble:2148", {
        5: "NSEL", 6: "A0", 7: "A1", 4: "A2", 3: "A3", 2: "A4",
        1: "A5", 17: "A6", 16: "A7", 15: "A9",
        14: "RD0", 13: "RD1", 12: "RD2", 11: "RD3",
        8: "A15", 10: "WE_N", 9: GND, 18: VCC}, "RAM 512 x 8 (as 1K x 4)"),

    # a two-bit Johnson counter on 4 MHz: PHI0 (FF1) and QUAD (FF2) are both
    # 1 MHz square waves, QUAD a quarter cycle (250 ns) behind PHI0
    "U4": part("74LS76A", "74xx:74LS76", {
        1: "CLK4", 2: "PU", 3: "PU", 4: "QUAD_N", 16: "QUAD",
        15: "PHI0", 14: "PHI0_N",
        6: "CLK4", 7: "PU", 8: "PU", 9: "PHI0", 12: "PHI0_N",
        11: "QUAD", 10: "QUAD_N",
        5: VCC, 13: GND}, "PHI0 and quadrature clock"),

    # half 1: RAM read and ROM read while PHI1 is low (B A = A15 R/W), so the
    #         drivers stay on until just after PHI2 has fallen
    # half 2: on a write, /WE = PHI0 and CLK4 (B A = PHI0 CLK4, output 3)
    "U7": part("74LS139", "74xx:74LS139", {
        1: "PHI1", 2: "RW", 3: "A15", 4: NC, 5: "RDRAM_N", 6: NC,
        7: "ROMOE_N",
        15: "RW", 14: "CLK4", 13: "PHI0", 12: NC, 11: NC, 10: NC, 9: "WE_N",
        8: GND, 16: VCC}, "Address decode, write pulse"),

    "U8": part("74LS257", "74xx:74LS257", {
        1: "NSEL", 15: "WE_N",
        2: "D0", 3: "D4", 4: "RD0", 5: "D1", 6: "D5", 7: "RD1",
        11: "D2", 10: "D6", 9: "RD2", 14: "D3", 13: "D7", 12: "RD3",
        8: GND, 16: VCC}, "Write nibble multiplexer"),

    # half 1: high nibble of a RAM read
    # half 2: four buffers in series delay QUAD to make A0, so that A0 moves
    #         after the first /WE pulse has ended
    "U10": part("74LS244", "74xx:74LS244", {
        1: "RDRAM_N",
        2: "RD0", 18: "D4", 4: "RD1", 16: "D5",
        6: "RD2", 14: "D6", 8: "RD3", 12: "D7",
        19: GND,
        11: "QUAD", 9: "DLY1", 13: "DLY1", 7: "DLY2",
        15: "DLY2", 5: "DLY3", 17: "DLY3", 3: "NSEL",
        10: GND, 20: VCC}, "High nibble read, A0 delay"),

    "U11": part("74LS173", "74xx:74LS173", {
        1: "RDRAM_N", 2: "RDRAM_N", 7: "NSEL", 9: GND, 10: GND, 15: GND,
        14: "RD0", 13: "RD1", 12: "RD2", 11: "RD3",
        3: "D0", 4: "D1", 5: "D2", 6: "D3",
        8: GND, 16: VCC}, "Low nibble read latch"),

    "R1": part("4k7", "Device:R", {1: VCC, 2: "RES_N"}, "Reset pull-up"),
    "R2": part("3k3", "Device:R", {1: VCC, 2: "PU"}, "Inactive-input pull-up"),
    "R3": part("10k", "Device:R", {1: VCC, 2: "RXD"}, "RXD idle pull-up"),
    "R4": part("10k", "Device:R", {1: "A13", 2: "TXD"}, "TXD filter"),
    "C15": part("2n2", "Device:C", {1: "TXD", 2: GND}, "TXD filter"),
    "C1": part("10uF", "Device:C_Polarized", {1: "RES_N", 2: GND},
               "Power-on reset"),
    "SW1": part("RESET", "Switch:SW_Push", {1: "RES_N", 2: GND}),
    "J1": part("5V IN", "Connector_Generic:Conn_01x02", {1: VCC, 2: GND}),
    "J2": part("SERIAL TTL", "Connector_Generic:Conn_01x03",
               {1: GND, 2: "TXD", 3: "RXD"}, "GND, TXD out, RXD in"),
    "C2": part("47uF", "Device:C_Polarized", {1: VCC, 2: GND}, "Bulk"),
}

# one 100nF per IC, numbered as on the 2114 board (C8, C9, C12 not used)
DECOUPLED = {"X1": "C3", "U1": "C4", "U2": "C5", "U3": "C6", "U4": "C7",
             "U7": "C10", "U8": "C11", "U10": "C13", "U11": "C14"}
for _ref, _cap in DECOUPLED.items():
    PARTS[_cap] = part("100nF", "Device:C", {1: VCC, 2: GND},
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
