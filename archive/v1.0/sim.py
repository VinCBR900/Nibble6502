"""
File    : sim.py
Version : 1.0
Purpose : Generate a Verilog top level directly from design.PARTS and run it
          against the delay models in models.v over timing corners.
Usage   : python3 sim/sim.py        (needs Icarus Verilog)
History : 1.0  2026-12-28  First release.
"""
import itertools
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import design  # noqa: E402

MODELS = {"74xx:74LS00": "ls00", "74xx:74LS04": "ls04",
          "74xx:74LS10": "ls10", "74xx:74LS74": "ls74",
          "74xx:74LS75": "ls75", "74xx:74LS173": "ls173",
          "74xx:74LS244": "ls244", "74xx:74LS373": "ls373",
          "Oscillator:CXO_DIP14": "osc", "nibble:2114": "ram2114",
          "nibble:2716": "rom2716"}


def top():
    """
    Purpose : Build the top-level Verilog text from the netlist.
    Inputs  : design.PARTS.
    Outputs : str.
    Clobbers: nothing.
    """
    names = [n for n in design.nets() if n not in (design.VCC, design.GND)]
    v = ["`timescale 1ns/1ps", "module top;", "  supply1 vcc; supply0 gnd;"]
    v += [f"  wire n_{n.replace('+', '')};" for n in names]

    def w(net):
        """In: net name. Out: Verilog expression. Clobbers: nothing."""
        if net == design.VCC:
            return "vcc"
        if net == design.GND:
            return "gnd"
        return f"n_{net}"

    v.append("  pullup(n_PU);")
    for ref, p in design.PARTS.items():
        if p["lib"] in MODELS:
            conn = ", ".join(f".p{k}({w(n) if n else ''})"
                             for k, n in sorted(p["pins"].items()))
            v.append(f"  {MODELS[p['lib']]} {ref}({conn});")

    cpu = design.PARTS["U1"]["pins"]
    db = [cpu[k] for k in (26, 27, 28, 29, 30, 31, 32, 33)]
    ab = [cpu[k] for k in (25, 24, 23, 22, 20, 19, 18, 17,
                           16, 15, 14, 13, 12, 11, 10, 9)]
    v.append("  wire [15:0] ab;")
    for i, net in enumerate(reversed(ab)):
        if net:
            v.append(f"  assign n_{net} = ab[{i}];")
    v.append(f"  assign n_{cpu[34]} = rw_i; wire rw_i;")
    v.append(f"  cpu6502 U1(.p37(n_{cpu[37]}), .p39(n_{cpu[39]}), "
             f".db({{{', '.join('n_' + d for d in db)}}}), "
             ".ab(ab), .rw(rw_i));")
    v.append("endmodule")
    return "\n".join(v) + "\n"


def run(exe, **kw):
    """
    Purpose : Run one simulation corner.
    Inputs  : exe (compiled vvp path), kw -> plusargs.
    Outputs : (error count, full log).
    Clobbers: nothing.
    """
    args = [f"+{k}={v}" for k, v in kw.items()]
    log = subprocess.run(["vvp", "-n", exe] + args, capture_output=True,
                         text=True, check=True).stdout
    res = [x for x in log.splitlines() if x.startswith("RESULT")]
    return int(res[0].rsplit("=", 1)[1]), log


def main():
    """
    Purpose : Compile once, sweep corners per RAM grade, print a table.
    Inputs  : none.
    Outputs : stdout report.
    Clobbers: /tmp/nibble_top.v, /tmp/nibble.vvp.
    """
    open("/tmp/nibble_top.v", "w").write(top())
    subprocess.run(["iverilog", "-g2012", "-s", "cfg", "-s", "top", "-o",
                    "/tmp/nibble.vvp", os.path.join(HERE, "models.v"),
                    "/tmp/nibble_top.v"], check=True)
    grid = list(itertools.product([0, 1, 2, 3], [100, 200, 300], [0, 30, 60],
                                  [40, 50, 60]))
    for ta in (150, 200, 300, 450):
        bad, first = [], ""
        for ttl, tads, skew, duty in grid:
            err, log = run("/tmp/nibble.vvp", TA=ta, TTL=ttl, TADS=tads,
                           SKEW=skew, DUTY=duty, CYCLES=1500)
            if err:
                bad.append((ttl, tads, skew, duty))
                first = first or log
        print(f"2114 {ta}ns: {len(grid) - len(bad)}/{len(grid)} corners pass")
        if bad:
            print("  failing tADS:", sorted({b[1] for b in bad}),
                  " TTL:", sorted({b[2 - 2] for b in bad}))
            print("  " + "\n  ".join(first.splitlines()[:4]))


if __name__ == "__main__":
    main()
