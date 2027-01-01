"""
File    : test_basic.py
Version : 3.0
Copyright (c) 2026 Vincent Crabtree.  MIT License, see LICENSE.
https://github.com/VinCBR900/Nibble6502
Purpose : Run pbasic.bin on the 2148 board model: boot, demo, line entry,
          ASK, Ctrl-C, long lines, pasting, baud rate error and TXD filter
          values.  --full also runs the Mandelbrot demo to the end (several
          minutes).
Usage   : python3 test_basic.py [--full]        (pip install py65; make first)
History : 1.0  2026-12-30  First release.
          1.1  2026-12-31  Copyright, licence and repository URL added.
          3.0  2027-01-01  2148 / 6502A board: TXD-on-A13 filter checks,
                           deepest-stack Ctrl-C test.
"""
import os
import random
import re
import sys

from bench import BIT_US, Board

HERE = os.path.dirname(os.path.abspath(__file__))
ROM = open(os.path.join(HERE, "pbasic.bin"), "rb").read()
STACK_FLOOR = 0x6E                  # zero page variables end at $6D
fails = []


def check(name, ok, info=""):
    """In: test name, result, detail. Out: prints a line. Clobbers: fails."""
    print(f"{'ok  ' if ok else 'FAIL'} {name} {info}")
    if not ok:
        fails.append(name)


def booted():
    """Out: a Board sitting at the first prompt. Clobbers: nothing."""
    b = Board(ROM)
    b.expect("> ", 1e6)
    return b


def demo_lines():
    """Out: demo source lines from demo.asm comments. Clobbers: nothing."""
    text = open(os.path.join(HERE, "demo.asm")).read()
    return re.findall(r"CR\s+; (\d+ .*)", text)


def listing(b):
    """In: Board at the prompt. Out: LIST lines. Clobbers: b."""
    out = b.line("LI", timeout=2e6, char_gap=5000)
    return [s for s in out.replace("\n", "").split("\r") if s[:1].isdigit()]


def enter(b, lines):
    """In: Board, program lines. Out: none. Clobbers: b."""
    b.line("NE", char_gap=5000)
    for s in lines:
        b.line(s, char_gap=5000)


def mandelbrot():
    """Out: the demo picture computed here, without overflow. Clobbers: nothing."""
    def div(a, b):
        q = abs(a) // abs(b)
        return -q if (a < 0) != (b < 0) else q
    rows = []
    for d in range(-32, 29, 3):
        row = ""
        for c in range(-60, 3, 2):
            a, b, e = c, d, 0
            for n in range(1, 17):
                a, b = div(a * a, 32) - div(b * b, 32) + c, div(2 * a * b, 32) + d
                if 128 < div(a * a, 32) + div(b * b, 32):
                    e = n
                    break
            row += chr(e + 32) if e else " "
        rows.append(row)
    return rows


def main():
    """In: argv. Out: exit status 1 on failure. Clobbers: nothing."""
    random.seed(1)
    b = booted()
    check("boot banner", b.bus.out.startswith("pBASIC2.1\r\n> "), repr(b.bus.out))
    check("demo lists", listing(b) == demo_lines(), f"{len(demo_lines())} lines")

    enter(b, ['10 PR "HI";', '20 PR 6*7'])
    out = b.line("RU")
    check("store and run", "HI42\r\n" in out, repr(out))

    enter(b, ["10 ASK A", "20 PR A*2"])
    b.send("RU\r", char_gap=5000)
    b.expect("RU\r\r\n")
    b.run(us=20000)
    out = b.line("21")
    check("ASK input", "42\r\n" in out, repr(out))

    enter(b, ["10 GO10"])
    b.send("RU\r", char_gap=5000)
    b.expect("RU\r\r\n")
    b.run(us=200000)
    b.send("\x03")
    out = b.expect("> ", 1e6)
    check("Ctrl-C, silent loop", "\r\n> " in out, repr(out))
    check("program kept after Ctrl-C", listing(b) == ["10 GO10"])

    enter(b, ["10 PR 1", "20 GO10"])
    presses, clean = [], 0
    for trial in range(10):
        b.send("RU\r", char_gap=5000)
        b.expect("RU\r\r\n")
        b.run(us=20000 + random.randrange(20000))
        b.mark = len(b.bus.out)
        for n in range(1, 61):
            b.send("\x03")
            b.run(us=random.randrange(30000, 38000))
            if "> " in b.bus.out[b.mark:]:
                break
        presses.append(n)
        b.run(us=50000)
        b.mark = len(b.bus.out)
        clean += "5\r\n" in b.line("PR 5")
    check("Ctrl-C, printing loop", max(presses) < 60 and clean == 10,
          f"(key repeats needed: {presses})")

    b = booted()
    b.send("PR " + "1" * 70 + "\r", char_gap=3000)
    b.expect("\n> ", 2e6)
    out = b.line("PR 7")
    check("long line cut at 40", "7\r\n" in out and listing(b) == demo_lines())

    prog = ["10 I=1", "20 IF 5<I GO70", "30 PR I;", "40 I=I+1", "50 GO20",
            "70 PR", "80 END"]
    for cg, lg in ((2000, 100000),):
        b = booted()
        b.send("NE\r" + "".join(s + "\r" for s in prog), char_gap=cg, line_gap=lg)
        b.run(until=lambda: b.bus.k >= len(b.bus.frames), timeout=2e7)
        b.run(us=200000)
        b.mark = len(b.bus.out)
        check("paste, 2 ms char 100 ms line", listing(b) == prog)
    out = b.line("RU")
    check("pasted program runs", "12345" in out, repr(out))

    for err in (-0.03, 0.03):
        b = booted()
        out = b.line("PR 9*9*9", bit_us=BIT_US * (1 + err), char_gap=5000)
        check(f"sender bit time {err:+.0%}", "729\r\n" in out, repr(out))

    b = booted()
    enter(b, ["10 A=((((1+2)*3)+4)*5)", "20 PR A;", "30 GO10"])
    b.send("RU\r", char_gap=5000)
    b.expect("RU\r\r\n")
    b.min_sp = 0xFF
    for _ in range(200):                # keys arriving during evaluation
        b.run(us=random.randrange(3000, 9000))
        b.send("x")
    b.send("\x03\x03\x03", char_gap=40000)
    b.expect("\n> ", 2e6)
    check("4 bracket levels with keys arriving",
          b.min_sp + 1 >= STACK_FLOOR, f"lowest SP ${b.min_sp:02X}")

    for tau, th in ((10.0, 0.35), (33.0, 0.35), (22.0, 0.25), (22.0, 0.5)):
        b = Board(ROM, tau=tau, th=th)
        b.expect("> ", 1e6)
        ok = listing(b) == demo_lines()
        enter(b, ["10 I=0", "20 I=I+1", "30 IF I<200 GO20", "40 PR I"])
        out = b.line("RU", timeout=2e7)
        check(f"TXD filter {tau:g} us, threshold {th:g}",
              ok and "200\r\n" in out and not b.bus.framing_errors,
              f"lowest idle level {b.bus.vmin:.2f}")

    print(f"lowest stack pointer ${b.min_sp:02X}")
    if "--full" in sys.argv:
        b = booted()
        b.send("RU\r", char_gap=5000)
        b.expect("RU\r\r\n")
        start = b.bus.now()
        out = b.expect("\n> ", 3e9)
        rows = out.split("\r\n")[:-1]
        print("\n".join(rows))
        check("Mandelbrot matches reference", rows == mandelbrot(),
              f"{len(rows)} rows, {(b.bus.now() - start) / 1e6:.0f} s at 1 MHz")
        check("stack clear of variables", b.min_sp + 1 >= STACK_FLOOR,
              f"lowest SP ${b.min_sp:02X}")

    check("no TX framing errors", b.bus.framing_errors == 0)
    print("FAILED: " + ", ".join(fails) if fails else "all passed")
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    main()
