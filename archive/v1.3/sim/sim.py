"""
File    : sim.py
Version : 1.2
Purpose : Generate a Verilog top level directly from design.PARTS and run it
          against the delay models in models.v over timing corners.
Usage   : python3 sim/sim.py        (needs Icarus Verilog, about 10 minutes)
History : 1.0  2026-12-28  First release.
          1.1  2026-12-29  Adds RISE corners and separate duty sets.
          1.2  2026-12-29  Runs corners in parallel; separate fixed and random
                           delay columns; ROM-resident-code case; no fixed
                           temporary file names.
"""
import itertools
import os
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor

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


def sweep(exe, ta, duties, ttls, **extra):
    """
    Purpose : Run every delay corner for one RAM grade, in parallel.
    Inputs  : exe, ta (ns), duties (clock high %), ttls (delay modes),
              extra -> further plusargs.
    Outputs : (number of corners, list of failing (corner, log)).
    Clobbers: nothing.
    """
    grid = list(itertools.product(ttls, [100, 200, 300], [0, 30, 60],
                                  [10, 40], duties))

    def one(c):
        """In: corner tuple. Out: (corner, errors, log). Clobbers: nothing."""
        ttl, tads, skew, rise, duty = c
        err, log = run(exe, TA=ta, TTL=ttl, TADS=tads, SKEW=skew, RISE=rise,
                       DUTY=duty, CYCLES=1500, **extra)
        return c, err, log

    with ThreadPoolExecutor(os.cpu_count() or 1) as pool:
        res = list(pool.map(one, grid))
    return len(grid), [(c, log) for c, err, log in res if err]


def compile_sim(work):
    """
    Purpose : Write the top level and compile it with the models.
    Inputs  : work (directory).
    Outputs : path of the compiled vvp file.
    Clobbers: work/top.v, work/sim.vvp.
    """
    src, exe = os.path.join(work, "top.v"), os.path.join(work, "sim.vvp")
    with open(src, "w") as f:
        f.write(top())
    subprocess.run(["iverilog", "-g2012", "-s", "cfg", "-s", "top", "-o", exe,
                    os.path.join(HERE, "models.v"), src], check=True)
    return exe


def cell(exe, ta, duties, ttls, **extra):
    """
    Purpose : Format one "passed/total" table entry and list first failures.
    Inputs  : as sweep().
    Outputs : (str, list of failing (corner, log)).
    Clobbers: nothing.
    """
    n, bad = sweep(exe, ta, duties, ttls, **extra)
    return f"{n - len(bad)}/{n}", bad


def main():
    """
    Purpose : Compile once, sweep corners per RAM grade, print the tables.
    Inputs  : none.
    Outputs : stdout report.
    Clobbers: a temporary directory, removed on exit.
    """
    cols = (("fixed delays", [0, 1, 2], {}),
            ("random typ..max", [3], {"MINDIV": 1}),
            ("random typ/2..max", [3], {"MINDIV": 2}))
    with tempfile.TemporaryDirectory() as work:
        exe = compile_sim(work)
        print("Corners passed, clock high time 45/50/55 %")
        for ta in (150, 200, 300, 450):
            row, fails = [], []
            for name, ttls, extra in cols:
                text, bad = cell(exe, ta, [45, 50, 55], ttls, **extra)
                row.append(f"{name} {text}")
                if name == "fixed delays":
                    fails = bad
            print(f"  2114 {ta}ns: " + ", ".join(row), flush=True)
            if ta == 150:
                for c, log in fails[:6]:
                    first = [x for x in log.splitlines() if x[:3] == "ERR"]
                    print("    (ttl,tads,skew,rise,duty)", c, first[:1])
        print("2114 150ns, program in ROM, fixed delays, 45/50/55 %:",
              cell(exe, 150, [45, 50, 55], [0, 1, 2], ROMCODE=1)[0])
        print("2114 150ns, fixed delays, 40/60 % clock:",
              cell(exe, 150, [40, 60], [0, 1, 2])[0])


if __name__ == "__main__":
    main()
