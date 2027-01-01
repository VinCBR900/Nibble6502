"""
File    : sim.py
Version : 3.1
Copyright (c) 2026 Vincent Crabtree.  MIT License, see LICENSE.
https://github.com/VinCBR900/Nibble6502
Purpose : Generate a Verilog top level directly from design.PARTS and run it
          against the delay models in models.v over timing corners.
Usage   : python3 sim/sim.py            full sweep (Icarus Verilog, minutes)
          python3 sim/sim.py quick      one corner per delay mode, with margins
          python3 sim/sim.py half       sweep at half speed: 2 MHz oscillator
                                        and a 1 MHz 6502's limits
          python3 sim/sim.py cmos       70 ns RAM with CMOS CPU limits
                                        (R65C02 2 MHz, W65C02S)
History : 1.0  2026-12-28  First release.
          1.1  2026-12-29  Adds RISE corners and separate duty sets.
          1.2  2026-12-29  Runs corners in parallel; separate fixed and random
                           delay columns; ROM-resident-code case; no fixed
                           temporary file names.
          2.0  2026-12-30  Design 2.0 parts; drives RXD; quick mode; the
                           ROM-resident-code case is no longer needed.
          2.1  2026-12-31  Copyright, licence and repository URL added.
          3.0  2027-01-01  2148 / 6502A board: its parts, RAM grades and CPU
                           limits; CPU PHI1 output.
          3.1  2027-01-01  Half-speed and CMOS CPU modes.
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

MODELS = {"74xx:74LS76": "ls76", "74xx:74LS139": "ls139",
          "74xx:74LS173": "ls173", "74xx:74LS244": "ls244",
          "74xx:74LS257": "ls257", "Oscillator:CXO_DIP14": "osc4",
          "nibble:2148": "ram2148", "nibble:2716": "rom2716"}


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
    phi2 = f"n_{cpu[39]}" if cpu[39] else ""       # PHI2 may be unused
    v.append(f"  cpu6502 U1(.p37(n_{cpu[37]}), .p39({phi2}), .p3(n_{cpu[3]}), "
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


def sweep(exe, ta, duties, ttls, tads=(50, 100, 150), **extra):
    """
    Purpose : Run every delay corner for one RAM grade, in parallel.
    Inputs  : exe, ta (ns), duties (clock high %), ttls (delay modes),
              tads (address delays, ns), extra -> further plusargs.
    Outputs : (number of corners, list of failing (corner, log)).
    Clobbers: nothing.
    """
    grid = list(itertools.product(ttls, tads, [0, 30, 60],
                                  [10, 40], duties))

    def one(c):
        """In: corner tuple. Out: (corner, errors, log). Clobbers: nothing."""
        ttl, delay, skew, rise, duty = c
        err, log = run(exe, TA=ta, TTL=ttl, TADS=delay, SKEW=skew, RISE=rise,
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


def quick(exe):
    """
    Purpose : Run one nominal corner per delay mode and show the margins.
    Inputs  : exe.
    Outputs : stdout; returns the total error count.
    Clobbers: nothing.
    """
    total = 0
    for ttl, extra in ((0, {}), (1, {}), (2, {}), (3, {"MINDIV": 2})):
        err, log = run(exe, TA=70, TTL=ttl, CYCLES=4000, **extra)
        total += err
        print(f"TTL mode {ttl}:")
        for line in log.splitlines():
            if line.split(" ")[0] in ("ERR", "RESULT", "MARGIN", "SERIAL"):
                print("   ", line)
    return total


def cmos(exe):
    """
    Purpose : Try the 70 ns RAM with CMOS CPU data sheet limits.
              R65C02 2 MHz: its clock output lags its input by "skew" (50 ns max, no min
              given); its PHI1 may rise 20 ns before PHI2 falls (td = -20).
              W65C02S: PHI2 is the input clock itself (skew 0).  Its input
              voltage levels are not modelled.
    Inputs  : exe.
    Outputs : stdout: R65C02 corners passed per skew and td; W65C02S error
              counts per gate delay mode.
    Clobbers: nothing.
    """
    print("R65C02 2 MHz, corners passed")
    limits = dict(TADS=100, TMDS=110, TDSU=60, THA=15, THW=30)
    for name, ttls, extra in (("fixed delays", [0, 1, 2], {}),
                              ("random typ..max", [3], {"MINDIV": 1}),
                              ("random typ/2..max", [3], {"MINDIV": 2})):
        for skew, td in ((0, 5), (20, 5), (50, 5), (20, -20), (50, -20)):
            grid = list(itertools.product(ttls, [45, 50, 55]))
            ok = sum(not run(exe, TA=70, TTL=t, DUTY=d, SKEW=skew, TD=td,
                             CYCLES=1500, **limits, **extra)[0]
                     for t, d in grid)
            print(f"  {name:18} skew {skew:2} td {td:3}: {ok}/{len(grid)}",
                  flush=True)
    print("W65C02S, errors in 4000 cycles")
    limits = dict(TADS=30, TMDS=25, TDSU=10, THA=10, THW=10, SKEW=0)
    for name, ttl, extra in (("all typ", 0, {}), ("all max", 1, {}),
                             ("all typ/3", 2, {}),
                             ("random typ..max", 3, {"MINDIV": 1})):
        err = run(exe, TA=70, TTL=ttl, CYCLES=4000, **limits, **extra)[0]
        print(f"  {name:18} {err}", flush=True)


def main():
    """
    Purpose : Compile once, then run the quick check or a sweep.
    Inputs  : sys.argv.
    Outputs : stdout report; exit status 1 if the 70 ns part fails anywhere
              with fixed or typ..max delays.
    Clobbers: a temporary directory, removed on exit.
    """
    cols = (("fixed delays", [0, 1, 2], {}),
            ("random typ..max", [3], {"MINDIV": 1}),
            ("random typ/2..max", [3], {"MINDIV": 2}))
    failed = False
    half = sys.argv[1:] == ["half"]
    # half speed: 2 MHz oscillator, 1 MHz 6502 address, write and set-up limits
    limits = dict(SLOW=2, TMDS=200, TDSU=100) if half else {}
    tads = (100, 200, 300) if half else (50, 100, 150)
    with tempfile.TemporaryDirectory() as work:
        exe = compile_sim(work)
        if sys.argv[1:] == ["cmos"]:
            sys.exit(cmos(exe))
        if sys.argv[1:] == ["quick"]:
            sys.exit(1 if quick(exe) else 0)
        print("Corners passed, clock high time 45/50/55 %")
        for ta, part in ((45, "2148H-45"), (55, "2148H-55"), (70, "2148H"),
                         (100, "2114AL-1"), (150, "2114AL-3")):
            row = []
            for name, ttls, extra in cols:
                text, bad = cell(exe, ta, [45, 50, 55], ttls, tads=tads,
                                 **extra, **limits)
                row.append(f"{name} {text}")
                if ta == 70 and bad:
                    failed = failed or extra.get("MINDIV") != 2
                    for c, log in bad[:5]:
                        first = [x for x in log.splitlines() if x[:3] == "ERR"]
                        print("    (ttl,tads,skew,rise,duty)", c, first[:1])
            print(f"  {part} {ta}ns: " + ", ".join(row), flush=True)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
