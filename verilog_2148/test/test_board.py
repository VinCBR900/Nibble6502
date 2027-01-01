"""
File    : test_board.py
Version : 3.0
Copyright (c) 2026 Vincent Crabtree.  MIT License, see LICENSE.
https://github.com/VinCBR900/Nibble6502
Purpose : Check board.v with Icarus Verilog against the instruction-level model
          in firmware_2148/bench.py, then type at it over the serial pins.
Usage   : python3 verilog_2148/test/test_board.py      (needs py65 and iverilog)
History : 1.0  2026-12-30  First release.
          1.1  2026-12-31  Copyright, licence and repository URL added.
          3.0  2027-01-01  2148 / 6502A board: 4 clocks per CPU cycle.
"""
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
VDIR = os.path.dirname(HERE)
FW = os.path.join(os.path.dirname(VDIR), "firmware_2148")
sys.path.insert(0, FW)
from bench import Board  # noqa: E402


def simulate(work, ticks, text=None, log=False):
    """
    Purpose : Run the compiled test bench once.
    Inputs  : work dir, clocks, typed text, whether to log instructions.
    Outputs : (screen text, console output, log lines).
    Clobbers: files in work.
    """
    args = ["vvp", "-n", "tb.vvp", f"+TICKS={ticks}"]
    if text is not None:
        with open(os.path.join(work, "in.txt"), "wb") as f:
            f.write(text.encode("latin-1"))
        args.append("+IN=in.txt")
    if log:
        args.append("+LOG=v.log")
    con = subprocess.run(args, cwd=work, capture_output=True, text=True,
                         check=True).stdout
    with open(os.path.join(work, "out.txt"), "rb") as f:
        out = f.read().decode("latin-1")
    lines = []
    if log:
        with open(os.path.join(work, "v.log")) as f:
            lines = [tuple(map(int, s.split())) for s in f]
    return out, con, lines


def lockstep(vlog):
    """
    Purpose : Compare the clocks taken by every instruction with the model
              (4 per CPU cycle).
    Inputs  : (pc, tick) pairs from the simulation.
    Outputs : (number compared, first difference or None).
    Clobbers: nothing.
    """
    with open(os.path.join(FW, "pbasic.bin"), "rb") as f:
        b = Board(f.read())
    prev = (b.cpu.pc, b.bus.now())
    for i in range(len(vlog) - 1):
        b.cpu.step()
        cur = (b.cpu.pc, b.bus.now())
        v = (vlog[i][0], vlog[i + 1][1] - vlog[i][1])
        m = (prev[0], int(4 * (cur[1] - prev[1])))
        if v != m:
            return i, f"instruction {i}: verilog ${v[0]:04X} {v[1]} clocks, " \
                      f"model ${m[0]:04X} {m[1]} clocks"
        prev = cur
    return len(vlog) - 1, None


def main():
    """
    Purpose : Compile, compare timing, then check typed commands.
    Inputs  : none.
    Outputs : report; exit status 1 on failure.
    Clobbers: a temporary directory.
    """
    bad = 0
    with tempfile.TemporaryDirectory() as work:
        subprocess.run(["iverilog", "-g2012", "-I", VDIR, "-o",
                        os.path.join(work, "tb.vvp"),
                        os.path.join(HERE, "tb.v")], check=True)
        out, con, vlog = simulate(work, 1200000, log=True)
        n, diff = lockstep(vlog)
        ok = diff is None and n > 50000 and "contention 0" in con
        bad += not ok
        print(f"{'ok  ' if ok else 'FAIL'} boot: {n} instructions match the "
              f"model clock for clock; {diff or 'no bus contention'}")

        typed = ("PR 6*7\rNE\r10 ASK A\r20 PR A*A\rRU\r12\r"
                 "NE\r10 GO10\rRU\r\x03PR 5\r")
        out, con, _ = simulate(work, 7000000, typed)
        want = ["pBASIC2.1", "\r\n42\r\n", "\r\n144\r\n", "\r\n5\r\n"]
        ok = all(w in out for w in want) and "framing" not in con \
            and "contention 0" in con and "!" not in out
        bad += not ok
        print(f"{'ok  ' if ok else 'FAIL'} typed: PR, ASK, Ctrl-C  "
              f"{'' if ok else repr(out)}")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
