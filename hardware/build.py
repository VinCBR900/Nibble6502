"""
File    : build.py
Version : 2.1
Copyright (c) 2026 Vincent Crabtree.  MIT License, see LICENSE.
https://github.com/VinCBR900/Nibble6502
Origin  : the schematic it writes embeds symbols from the KiCad official
          libraries, https://gitlab.com/kicad/libraries/kicad-symbols
          (CC BY-SA 4.0 with the KiCad design exception).  The 6502, 2716
          and 2114 symbols are drawn here.
Purpose : Turn the netlist in design.py into a KiCad 7 project (schematic,
          symbol library, project file), a readable netlist and a PDF, then
          export KiCad's netlist from the schematic and check that it matches
          design.py pin for pin.
Usage   : python3 build.py            (needs KiCad 7 symbols and kicad-cli)
          Edit design.py, not the generated files.
History : 1.0  2026-12-29  First release.
          2.0  2026-12-30  Sheet layout and notes for design 2.0 (8 TTL ICs
                           and the serial header J2).
          2.1  2026-12-31  Copyright, licence and repository URL added
                           to the outputs; no local paths in the .net file.
"""
import json
import os
import re
import subprocess
import sys
import uuid

import design

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "kicad")
SYMDIR = os.environ.get("KICAD_SYMBOL_DIR", "/usr/share/kicad/symbols")
PROJECT = "nibble6502"
DATE = "2026-12-31"
G = 2.54                                  # placement grid, mm

# pin layouts of the three symbols KiCad does not supply:
# (name, number, side); None leaves a gap
CUSTOM = {
    "6502": (
        [("~{RES}", 40), ("PHI0", 37), None, ("RDY", 2), ("~{IRQ}", 4),
         ("~{NMI}", 6), ("SO", 38), None, ("PHI1", 3), ("PHI2", 39),
         ("SYNC", 7), ("R/~{W}", 34), None, ("NC", 5), ("NC", 35),
         ("NC", 36)],
        [(f"A{i}", p) for i, p in enumerate(
            [9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20,
             22, 23, 24, 25])] + [None] +
        [(f"D{i}", 33 - i) for i in range(8)],
        [("VCC", 8)], [("VSS", 1), ("VSS", 21)]),
    "2716": (
        [(f"A{i}", p) for i, p in enumerate(
            [8, 7, 6, 5, 4, 3, 2, 1, 23, 22, 19])] +
        [None, ("~{CE}", 18), ("~{OE}", 20), ("VPP", 21)],
        [(f"D{i}", p) for i, p in enumerate(
            [9, 10, 11, 13, 14, 15, 16, 17])],
        [("VCC", 24)], [("GND", 12)]),
    "2114": (
        [(f"A{i}", p) for i, p in enumerate(
            [5, 6, 7, 4, 3, 2, 1, 17, 16, 15])] +
        [None, ("~{CS}", 8), ("~{WE}", 10)],
        [(f"I/O{i + 1}", p) for i, p in enumerate([14, 13, 12, 11])],
        [("VCC", 18)], [("GND", 9)]),
}

FOOTPRINTS = {
    "Device:R": "Resistor_THT:R_Axial_DIN0207_L6.3mm_D2.5mm_P10.16mm_Horizontal",
    "Device:C": "Capacitor_THT:C_Disc_D5.0mm_W2.5mm_P5.00mm",
    "Device:C_Polarized": "Capacitor_THT:CP_Radial_D6.3mm_P2.50mm",
    "Switch:SW_Push": "Button_Switch_THT:SW_PUSH_6mm",
    "Connector_Generic:Conn_01x02":
        "Connector_PinHeader_2.54mm:PinHeader_1x02_P2.54mm_Vertical",
    "Connector_Generic:Conn_01x03":
        "Connector_PinHeader_2.54mm:PinHeader_1x03_P2.54mm_Vertical",
    "Oscillator:CXO_DIP14": "Oscillator:Oscillator_DIP-14",
}
DIP = {14: "7.62", 16: "7.62", 18: "7.62", 20: "7.62",
       24: "15.24", 40: "15.24"}

# (reference, unit) -> position in mm.  Unit None = the only unit.
PLACE = {
    ("X1", 1): (35, 45),
    ("R2", 1): (33, 92), ("R3", 1): (58, 92),
    ("R1", 1): (33, 140), ("C1", 1): (33, 177), ("SW1", 1): (60, 177),
    ("J1", 1): (40, 228), ("C2", 1): (60, 228),
    ("U5", 2): (90, 40), ("U5", 3): (90, 62),         # flip-flop clock delay
    ("U5", 1): (90, 90),                              # write decode
    ("U6", 1): (90, 115), ("U6", 2): (90, 140),       # stretch, /WE
    ("U6", 3): (90, 170),                             # spare gate
    ("U4", 1): (130, 52), ("U4", 2): (130, 100),
    ("U1", 1): (190, 75), ("U2", 1): (190, 165),
    ("U7", 1): (255, 65), ("U9", 1): (255, 135), ("J2", 1): (262, 195),
    ("U3", 1): (320, 55), ("U8", 1): (320, 130),
    ("U11", 1): (378, 58), ("U10", 1): (378, 138),
}
POWER_UNITS = {"U4": (112, 228), "U5": (137, 228), "U6": (162, 228)}
HEADINGS = [(20, 22, "CLOCK AND CYCLE STRETCH"), (20, 122, "RESET"),
            (172, 22, "CPU AND ROM"), (236, 22, "DECODE AND SERIAL"),
            (300, 22, "RAM AND WRITE MUX"), (362, 22, "READ DATA PATH"),
            (20, 205, "POWER AND DECOUPLING")]


def uid(*key):
    """
    Purpose : Repeatable UUID so rebuilding does not churn the files.
    Inputs  : any values.
    Outputs : str.
    Clobbers: nothing.
    """
    return str(uuid.uuid5(uuid.NAMESPACE_URL, "nibble/" + repr(key)))


def snap(v):
    """
    Purpose : Round a coordinate to the 1.27 mm connection grid.
    Inputs  : v (mm).
    Outputs : float.
    Clobbers: nothing.
    """
    return round(round(v / 1.27) * 1.27, 2)


def block(src, start):
    """
    Purpose : Cut one balanced s-expression out of a text.
    Inputs  : src (str), start (index of its opening bracket).
    Outputs : str.
    Clobbers: nothing.
    """
    depth, quoted, i = 0, False, start
    while True:
        c = src[i]
        if c == '"' and src[i - 1] != "\\":
            quoted = not quoted
        elif not quoted and c == "(":
            depth += 1
        elif not quoted and c == ")":
            depth -= 1
            if not depth:
                return src[start:i + 1]
        i += 1


def custom_symbol(name, lib_prefix):
    """
    Purpose : Draw a box symbol from the CUSTOM pin table.
    Inputs  : name (key of CUSTOM), lib_prefix ("nibble:" or "").
    Outputs : symbol s-expression (str).
    Clobbers: nothing.
    """
    left, right, top, bottom = CUSTOM[name]
    rows = max(len(left), len(right))
    half_h = ((rows + 1) // 2 + 1) * G
    half_w = 4 * G
    y0 = half_h - 2 * G
    pins = []

    def pin(nm, num, x, y, ang, kind):
        """In: pin data. Out: none. Clobbers: pins."""
        pins.append(
            f'(pin {kind} line (at {x:.2f} {y:.2f} {ang}) (length 2.54) '
            f'(name "{nm}" (effects (font (size 1.27 1.27)))) '
            f'(number "{num}" (effects (font (size 1.27 1.27)))))')

    for side, x, ang in ((left, -half_w - G, 0), (right, half_w + G, 180)):
        for row, item in enumerate(side):
            if item:
                nm, num = item
                pin(nm, num, x, y0 - row * G, ang,
                    "no_connect" if nm == "NC" else "passive")
    for side, y, ang in ((top, half_h + G, 270), (bottom, -half_h - G, 90)):
        for i, (nm, num) in enumerate(side):
            pin(nm, num, (i - (len(side) - 1) / 2) * 2 * G, y, ang,
                "power_in")
    nl = "\n      "
    return (
        f'(symbol "{lib_prefix}{name}" (in_bom yes) (on_board yes)\n'
        f'    (property "Reference" "U" (at 0 {half_h + 6:.2f} 0) '
        f'(effects (font (size 1.27 1.27))))\n'
        f'    (property "Value" "{name}" (at 0 {-half_h - 6:.2f} 0) '
        f'(effects (font (size 1.27 1.27))))\n'
        f'    (symbol "{name}_0_1" (rectangle (start {-half_w:.2f} '
        f'{half_h:.2f}) (end {half_w:.2f} {-half_h:.2f}) '
        f'(stroke (width 0.254) (type default)) (fill (type background))))\n'
        f'    (symbol "{name}_1_1"\n      {nl.join(pins)}))')


def load_symbol(lib_id):
    """
    Purpose : Fetch a symbol definition and list its pins by unit.
    Inputs  : lib_id "Library:Name".
    Outputs : (s-expression named lib_id, {unit: [(number, x, y, angle)]},
              half height of the whole symbol).
    Clobbers: nothing.
    """
    lib, name = lib_id.split(":")
    if lib == "nibble":
        text = custom_symbol(name, "nibble:")
    else:
        with open(os.path.join(SYMDIR, lib + ".kicad_sym")) as f:
            src = f.read()
        text = block(src, src.index(f'(symbol "{name}" '))
        if "(extends " in text:
            sys.exit(f"{lib_id}: derived symbols are not handled")
        text = text.replace(f'(symbol "{name}" ', f'(symbol "{lib_id}" ', 1)
    units, ys = {}, [0.0]
    for m in re.finditer(r'\(symbol "[^"]*_(\d+)_(\d+)"', text):
        unit, style = int(m.group(1)), int(m.group(2))
        if style > 1:                       # De Morgan alternative
            continue
        sub = block(text, m.start())
        for p in re.finditer(r"\(pin \w+ \w+ \(at ([-\d.]+) ([-\d.]+) "
                             r"(\d+)\)", sub):
            body = block(sub, p.start())
            num = re.search(r'\(number "([^"]+)"', body).group(1)
            x, y, ang = float(p[1]), float(p[2]), int(p[3])
            units.setdefault(unit or 1, []).append((int(num), x, y, ang))
            ys.append(abs(y))
    return text, units, max(ys)


class Sheet:
    """Collects schematic items as text."""

    def __init__(self):
        """
        Purpose : Start an empty sheet.
        Inputs  : none.  Outputs: none.  Clobbers: self.
        """
        self.items = []
        self.root = uid("root")
        self.npwr = 0

    def wire(self, a, b):
        """
        Purpose : Draw a wire.
        Inputs  : a, b (x, y).  Outputs: none.  Clobbers: self.items.
        """
        self.items.append(
            f"(wire (pts (xy {a[0]} {a[1]}) (xy {b[0]} {b[1]})) "
            f'(stroke (width 0) (type default)) (uuid {uid("w", a, b)}))')

    def label(self, net, at, direction):
        """
        Purpose : Attach a global label to a point.
        Inputs  : net, at (x, y), direction of travel (dx, dy).
        Outputs : none.  Clobbers: self.items.
        """
        ang, just = {(-1, 0): (180, "right"), (1, 0): (0, "left"),
                     (0, -1): (90, "left"), (0, 1): (270, "right")}[direction]
        self.items.append(
            f'(global_label "{net}" (shape passive) (at {at[0]} {at[1]} '
            f"{ang}) (effects (font (size 1.27 1.27)) (justify {just})) "
            f'(uuid {uid("l", net, at)}))')

    def noconnect(self, at):
        """
        Purpose : Mark a deliberately open pin.
        Inputs  : at (x, y).  Outputs: none.  Clobbers: self.items.
        """
        self.items.append(f'(no_connect (at {at[0]} {at[1]}) '
                          f'(uuid {uid("nc", at)}))')

    def text(self, s, at, size=2.0):
        """
        Purpose : Place free text.
        Inputs  : s, at (x, y), size (mm).  Outputs: none.
        Clobbers: self.items.
        """
        self.items.append(
            f'(text "{s}" (at {at[0]} {at[1]} 0) (effects (font (size {size} '
            f'{size})) (justify left bottom)) (uuid {uid("t", s, at)}))')

    def symbol(self, lib_id, ref, value, unit, at, pins, fp="", ref_at=None,
               val_at=None, hide_ref=False):
        """
        Purpose : Place one symbol unit.
        Inputs  : library id, reference, value, unit, position, pin numbers,
                  footprint, field positions, hide_ref.
        Outputs : none.  Clobbers: self.items.
        """
        x, y = at
        ref_at = ref_at or (x, y - 7)
        val_at = val_at or (x, y + 7)
        hide = " hide" if hide_ref else ""
        font = "(font (size 1.27 1.27))"
        pl = " ".join(f'(pin "{p}" (uuid {uid(ref, unit, p)}))' for p in pins)
        self.items.append(
            f'(symbol (lib_id "{lib_id}") (at {x} {y} 0) (unit {unit}) '
            "(in_bom yes) (on_board yes) (dnp no)\n"
            f'    (uuid {uid(ref, unit)})\n'
            f'    (property "Reference" "{ref}" (at {ref_at[0]} {ref_at[1]} '
            f"0) (effects {font}{hide}))\n"
            f'    (property "Value" "{value}" (at {val_at[0]} {val_at[1]} 0) '
            f"(effects {font}))\n"
            f'    (property "Footprint" "{fp}" (at {x} {y} 0) '
            f"(effects {font} hide))\n"
            f'    (property "Datasheet" "~" (at {x} {y} 0) '
            f"(effects {font} hide))\n"
            f"    {pl}\n"
            f'    (instances (project "{PROJECT}" (path "/{self.root}" '
            f'(reference "{ref}") (unit {unit})))))')

    def power(self, net, at):
        """
        Purpose : Place a +5V or GND power symbol with its pin at a point.
        Inputs  : net, at (x, y).  Outputs: none.  Clobbers: self.items.
        """
        self.npwr += 1
        up = net == design.VCC
        self.symbol(f"power:{net}", f"#PWR{self.npwr:02d}", net, 1, at, [1],
                    val_at=(at[0], snap(at[1] + (-3.81 if up else 5.08))),
                    hide_ref=True)


def footprint(lib_id, npins):
    """
    Purpose : Choose a footprint name.
    Inputs  : lib_id, npins (package pin count).
    Outputs : str.
    Clobbers: nothing.
    """
    return FOOTPRINTS.get(lib_id) or \
        f"Package_DIP:DIP-{npins}_W{DIP[npins]}mm"


def connect(sheet, net, at, angle):
    """
    Purpose : Wire one pin to its net with a stub and a label or power symbol.
    Inputs  : sheet, net (or None), at (pin end), angle (library pin angle).
    Outputs : none.
    Clobbers: sheet.
    """
    if net is None:
        sheet.noconnect(at)
        return
    dx, dy = {0: (-1, 0), 180: (1, 0), 90: (0, 1), 270: (0, -1)}[angle]
    end = (snap(at[0] + dx * G), snap(at[1] + dy * G))
    sheet.wire(at, end)
    natural = (net == design.VCC and dy < 0) or (net == design.GND and dy > 0)
    if natural:
        sheet.power(net, end)
    else:
        sheet.label(net, end, (dx, dy))


def positions():
    """
    Purpose : Position of every symbol unit, adding the decoupling row.
    Inputs  : PLACE, POWER_UNITS.
    Outputs : dict (ref, unit) -> (x, y).
    Clobbers: nothing.
    """
    pos = dict(PLACE)
    for i in range(len(design.DECOUPLED)):
        pos[(f"C{i + 3}", 1)] = (30 + i * 19, 265)
    return pos


def schematic():
    """
    Purpose : Build the schematic text from design.PARTS.
    Inputs  : design.PARTS, positions().
    Outputs : str.
    Clobbers: nothing.
    """
    sheet = Sheet()
    pos = positions()
    cache = {}
    ids = [p["lib"] for p in design.PARTS.values()]
    ids += ["power:+5V", "power:GND", "power:PWR_FLAG"]
    for lib_id in ids:
        if lib_id not in cache:
            cache[lib_id] = load_symbol(lib_id)

    for ref, part in design.PARTS.items():
        lib_id = part["lib"]
        _, units, _ = cache[lib_id]
        npins = sum(len(v) for v in units.values())
        have = {p for v in units.values() for p, *_ in v}
        missing = set(part["pins"]) - have
        if missing:
            sys.exit(f"{ref}: symbol {lib_id} has no pin {missing}")
        if lib_id == "Oscillator:CXO_DIP14":
            npins = 14
        for unit, pins in sorted(units.items()):
            if (ref, unit) in pos:
                x, y = pos[(ref, unit)]
                unit_h = max(abs(py) for _, _, py, _ in pins)
            else:                                   # separate power unit
                x, y = POWER_UNITS[ref]
                unit_h = max(abs(py) for _, _, py, _ in pins)
            x, y = snap(x), snap(y)
            passive = ref[0] in "RC" or ref in ("SW1", "J1", "J2")
            if ref[0] in "RC":
                ref_at, val_at = (x + 4.5, y - 1.5), (x + 4.5, y + 1.5)
            elif passive:
                ref_at, val_at = (x, y - 6), (x, y + 6)
            else:
                ref_at = (x + 6, snap(y - unit_h - 2.5))
                val_at = (x + 6, snap(y + unit_h + 2.5))
                if max(len(units), 1) > 2 and ref not in POWER_UNITS:
                    ref_at, val_at = (x, y - 7), (x, y + 7)
            fp = "" if lib_id.startswith("power") else footprint(lib_id, npins) \
                if not (ref[0] in "RC" or ref in ("SW1", "J1", "J2", "X1")) \
                else FOOTPRINTS[lib_id]
            sheet.symbol(lib_id, ref, part["value"], unit, (x, y),
                         [p for p, *_ in pins], fp, ref_at, val_at)
            for num, px, py, ang in pins:
                at = (snap(x + px), snap(y - py))
                if num not in part["pins"]:
                    sys.exit(f"{ref} pin {num} missing from design.py")
                connect(sheet, part["pins"][num], at, ang)
        if ref.startswith("C") and part["note"].startswith("Decoupling for"):
            x, y = pos[(ref, 1)]
            sheet.text(part["note"].split()[-1], (snap(x + 3), snap(y + 7)),
                       1.27)

    # tell ERC the two rails are driven (they arrive through J1)
    for i, net in enumerate((design.VCC, design.GND)):
        at = (snap(80 + i * 12), snap(228))
        down = (at[0], snap(at[1] + G))
        sheet.symbol("power:PWR_FLAG", f"#FLG{i + 1:02d}", "PWR_FLAG", 1, at,
                     [1], val_at=(at[0], snap(at[1] - 5)), hide_ref=True)
        sheet.wire(at, down)
        sheet.label(net, down, (0, 1))

    for x, y, s in HEADINGS:
        sheet.text(s, (snap(x), snap(y)), 2.5)

    libs = "\n  ".join(cache[i][0] for i in cache)
    body = "\n  ".join(sheet.items)
    title = (
        '(title_block (title "6502 PoC with one 2114 as nibble-wide RAM") '
        f'(date "{DATE}") (rev "{version()}") '
        '(company "(c) 2026 Vincent Crabtree")\n'
        '    (comment 1 "Generated by build.py from design.py - do not edit '
        'here") (comment 2 "RAM $0000 (512 B, no A8); serial $8000 (D7 RXD, '
        'D0 TXD); ROM $C000") (comment 3 "2114 150 ns or faster; 2 MHz 45-55 '
        '% duty; U4 must be an LS76A") '
        '(comment 4 "MIT License. https://github.com/VinCBR900/Nibble6502"))')
    return (f"(kicad_sch (version 20230121) (generator eeschema)\n"
            f"  (uuid {sheet.root})\n  (paper \"A3\")\n  {title}\n"
            f"  (lib_symbols\n  {libs})\n  {body}\n"
            f'  (sheet_instances (path "/" (page "1"))))\n')


def version():
    """
    Purpose : Read the design version from the design.py header.
    Inputs  : design.__doc__.
    Outputs : str.
    Clobbers: nothing.
    """
    return re.search(r"Version : (\S+)", design.__doc__).group(1)


def readable():
    """
    Purpose : Plain text parts list and netlist.
    Inputs  : design.PARTS.
    Outputs : str.
    Clobbers: nothing.
    """
    out = [f"nibble6502 netlist, design version {version()} ({DATE})",
           "Copyright (c) 2026 Vincent Crabtree.  MIT License, see LICENSE.",
           "https://github.com/VinCBR900/Nibble6502",
           "Generated by build.py from design.py.", "", "PARTS"]
    for ref, p in design.PARTS.items():
        out.append(f"  {ref:4} {p['value']:14} {p['note']}")
    out += ["", "NETS  (net: ref.pin ...)"]
    for net, nodes in design.nets().items():
        line = f"  {net:8}" + " ".join(f"{r}.{p}" for r, p in nodes)
        while len(line) > 79:
            cut = line.rfind(" ", 10, 79)
            out.append(line[:cut])
            line = " " * 10 + line[cut + 1:]
        out.append(line)
    return "\n".join(out) + "\n"


def kicad_nets(path):
    """
    Purpose : Read the nets out of a KiCad netlist export.
    Inputs  : path.
    Outputs : dict net -> sorted [(ref, pin)], unconnected pins dropped.
    Clobbers: nothing.
    """
    with open(path) as f:
        src = f.read()
    out = {}
    for m in re.finditer(r"\(net \(code ", src):
        b = block(src, m.start())
        name = re.search(r'\(name "([^"]*)"\)', b).group(1)
        if name.startswith("unconnected-"):
            continue
        nodes = re.findall(r'\(node \(ref "([^"]+)"\) \(pin "([^"]+)"\)', b)
        out[name] = sorted((r, int(p)) for r, p in nodes)
    return out


def write(name, text):
    """
    Purpose : Write a file under kicad/.
    Inputs  : name, text.
    Outputs : full path.
    Clobbers: that file.
    """
    path = os.path.join(OUT, name)
    with open(path, "w") as f:
        f.write(text)
    return path


def main():
    """
    Purpose : Generate everything and verify the schematic's netlist.
    Inputs  : none.
    Outputs : files in kicad/ and netlist.txt; exit status 1 on mismatch.
    Clobbers: those files.
    """
    os.makedirs(OUT, exist_ok=True)
    write("nibble.kicad_sym",
          "(kicad_symbol_lib (version 20220914) (generator build_py)\n  "
          + "\n  ".join(custom_symbol(n, "") for n in CUSTOM) + ")\n")
    write("sym-lib-table",
          '(sym_lib_table\n  (lib (name "nibble")(type "KiCad")'
          '(uri "${KIPRJMOD}/nibble.kicad_sym")(options "")(descr "")))\n')
    write(f"{PROJECT}.kicad_pro", json.dumps(
        {"meta": {"filename": f"{PROJECT}.kicad_pro", "version": 1}},
        indent=2) + "\n")
    sch = write(f"{PROJECT}.kicad_sch", schematic())
    with open(os.path.join(HERE, "netlist.txt"), "w") as f:
        f.write(readable())

    net = os.path.join(OUT, f"{PROJECT}.net")
    subprocess.run(["kicad-cli", "sch", "export", "netlist", "--output", net,
                    sch], check=True)
    with open(net) as f:                  # keep this machine's paths out
        text = f.read().replace(OUT + os.sep, "")
    with open(net, "w") as f:
        f.write(text)
    subprocess.run(["kicad-cli", "sch", "export", "pdf", "--output",
                    os.path.join(OUT, f"{PROJECT}.pdf"), sch], check=True)

    want, got = design.nets(), kicad_nets(net)
    bad = sorted(n for n in set(want) | set(got) if want.get(n) != got.get(n))
    for n in bad:
        print(f"MISMATCH {n}: design {want.get(n)} kicad {got.get(n)}")
    print(f"netlist check: {len(want)} nets in design, {len(got)} in KiCad, "
          f"{len(bad)} differ")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
