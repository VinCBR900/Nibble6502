"""
File    : design.py
Version : 1.3
Purpose : Single source of truth for the nibble6502 PoC netlist
          (1 MHz 6502, one 2114 used as 512 x 8, 2716 system ROM).
Usage   : imported by build.py; "python3 design.py" prints a summary.
History : 1.0  2026-12-28  First release.
          1.1  2026-12-29  Address latch now held only for writes
                           (LEA = P NAND PEND); A8 moved to LS75 latch 3.
          1.2  2026-12-29  Each decoupling capacitor names its IC.  No
                           netlist change.
          1.3  2026-12-29  PHI0 taken from the divider's inverted output
                           through the spare inverter U5F.  This lengthens
                           PHI2 low (LS74 falls slower than it rises), which
                           the low-nibble read needs.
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
        1: GND, 2: "PU", 3: NC, 4: "PU", 5: NC, 6: "PU", 7: NC, 8: VCC,
        **addr([9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20,
                22, 23, 24, 25]),
        20: NC, 22: NC, 23: NC, 24: NC,          # A11-A14 unused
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
        18: "A15_N", 20: "RW_N", 21: VCC, 24: VCC, 12: GND},
        "System ROM $F800-$FFFF"),

    # 2114 A0 = nibble select, A1..A9 = latched CPU A0..A8
    "U3": part("2114AL-3", "nibble:2114", {
        5: "NSEL", 6: "LA0", 7: "LA1", 4: "LA2", 3: "LA3", 2: "LA4",
        1: "LA5", 17: "LA6", 16: "LA7", 15: "LA8",
        14: "RD0", 13: "RD1", 12: "RD2", 11: "RD3",
        8: GND, 10: "WE_N", 9: GND, 18: VCC}, "RAM 512 x 8 (as 1K x 4)"),

    # 74LS74: FF1 divides by 2; FF2 makes the 90 degree phase
    "U4": part("74LS74", "74xx:74LS74", {
        1: "PU", 2: "DIV_N", 3: "CLK2", 4: "PU", 5: "DIV", 6: "DIV_N",
        13: "PU", 12: "DIV", 11: "CLK2_N", 10: "PU", 9: "P", 8: NC,
        7: GND, 14: VCC}, "Clock phases"),

    "U5": part("74LS04", "74xx:74LS04", {
        1: "CLK2", 2: "CLK2_N",
        3: "A15", 4: "A15_N",
        5: "PHI2", 6: "PHI2_N",
        9: "PHI2_N", 8: "NSEL",
        11: "P", 10: "P_N",
        13: "DIV_N", 12: "PHI0",
        7: GND, 14: VCC}, "Inverters"),

    "U6": part("74LS00", "74xx:74LS00", {
        1: "NSEL", 2: "CLK2", 3: "GAP_N",
        4: "RW", 5: "RW", 6: "RW_N",
        9: "A15_N", 10: "RW_N", 8: "WC_N",
        12: "P", 13: "PEND", 11: "LEA",
        7: GND, 14: VCC}, "Gates"),

    "U7": part("74LS10", "74xx:74LS10", {
        1: "PEND", 2: "P", 13: "GAP_N", 12: "WE_N",
        3: "PEND", 4: "P", 5: "NSEL", 6: "OEW_N",
        9: "A15_N", 10: "RW", 11: "PHI2", 8: "RDRAM_N",
        7: GND, 14: VCC}, "Strobe decode"),

    "U8": part("74LS373", "74xx:74LS373", {
        1: GND, 11: "LEA",
        3: "A0", 2: "LA0", 4: "A1", 5: "LA1", 7: "A2", 6: "LA2",
        8: "A3", 9: "LA3", 13: "A4", 12: "LA4", 14: "A5", 15: "LA5",
        17: "A6", 16: "LA6", 18: "A7", 19: "LA7",
        10: GND, 20: VCC}, "Address latch A0-A7"),

    # latch 2 = write-pending (held while P=1), latch 3 = A8 (held with A0-A7)
    "U9": part("74LS75", "74xx:74LS75", {
        3: "WC_N", 15: NC, 14: "PEND", 13: "P_N",
        6: "A8", 10: "LA8", 11: NC, 4: "LEA",
        2: GND, 7: GND, 16: NC, 1: NC, 9: NC, 8: NC,
        5: VCC, 12: GND}, "Latch A8 and write-pending"),

    "U10": part("74LS244", "74xx:74LS244", {
        1: "RDRAM_N",
        2: "RD0", 18: "D4", 4: "RD1", 16: "D5",
        6: "RD2", 14: "D6", 8: "RD3", 12: "D7",
        19: "OEW_N",
        11: "D4", 9: "RD0", 13: "D5", 7: "RD1",
        15: "D6", 5: "RD2", 17: "D7", 3: "RD3",
        10: GND, 20: VCC}, "High nibble, read and write"),

    "U11": part("74LS173", "74xx:74LS173", {
        1: "RDRAM_N", 2: "RDRAM_N", 7: "PHI2", 9: GND, 10: GND, 15: GND,
        14: "RD0", 13: "RD1", 12: "RD2", 11: "RD3",
        3: "D0", 4: "D1", 5: "D2", 6: "D3",
        8: GND, 16: VCC}, "Low nibble read latch"),

    "U12": part("74LS173", "74xx:74LS173", {
        1: "WE_N", 2: "NSEL", 7: "PHI2_N", 9: GND, 10: GND, 15: GND,
        14: "D0", 13: "D1", 12: "D2", 11: "D3",
        3: "RD0", 4: "RD1", 5: "RD2", 6: "RD3",
        8: GND, 16: VCC}, "Low nibble write latch"),

    "R1": part("4k7", "Device:R", {1: VCC, 2: "RES_N"}, "Reset pull-up"),
    "R2": part("3k3", "Device:R", {1: VCC, 2: "PU"}, "Inactive-input pull-up"),
    "C1": part("10uF", "Device:C_Polarized", {1: "RES_N", 2: GND},
               "Power-on reset"),
    "SW1": part("RESET", "Switch:SW_Push", {1: "RES_N", 2: GND}),
    "J1": part("5V IN", "Connector_Generic:Conn_01x02", {1: VCC, 2: GND}),
    "C2": part("47uF", "Device:C_Polarized", {1: VCC, 2: GND}, "Bulk"),
}

# one 100nF per IC: C3..C15, in this order
DECOUPLED = ("X1", "U1", "U2", "U3", "U4", "U5", "U6", "U7", "U8", "U9",
             "U10", "U11", "U12")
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
