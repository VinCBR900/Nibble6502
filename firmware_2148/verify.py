"""
File    : verify.py
Version : 3.0
Copyright (c) 2026 Vincent Crabtree.  MIT License, see LICENSE.
https://github.com/VinCBR900/Nibble6502
Purpose : Run test.bin on the 2148 board model: clean (result and serial
          report), every byte value echoed with random timing and sender baud
          error, glitch rejection on RXD, then each stuck data, address or
          nibble-select line of the RAM.
Usage   : python3 verify.py            (pip install py65; make first)
History : 1.0  2026-12-29  First release.
          2.0  2026-12-30  Hardware 2.0 map, uses bench.py, checks serial.
          2.1  2026-12-31  Copyright, licence and repository URL added.
          3.0  2027-01-01  2148 / 6502A board; byte sweep and glitch tests.
"""
import os
import random
import sys

from bench import BIT_US, Board, Bus

ROM = open(os.path.join(os.path.dirname(os.path.abspath(__file__)),
                        "test.bin"), "rb").read()
FAILS = {0xFA00: "FAIL RAM", 0xFB00: "FAIL STACK", 0xFE00: "FAIL EXEC"}


def faulty(fault):
    """
    Purpose : Make a Bus whose RAM is the 2148's 1K x 4 array, with a fault.
    Inputs  : fault None, ("d", pin 0-3, v), ("a", line 1-9, v) or
              ("a", 0, v) for the nibble select.
    Outputs : a Bus subclass.
    Clobbers: nothing.
    """
    class Faulty(Bus):
        def __init__(self, rom, **kw):
            """In: ROM image, Bus options. Out: none. Clobbers: self."""
            super().__init__(rom, **kw)
            self.cells = [0x5] * 1024

        def cell(self, a, n):
            """In: CPU address, nibble. Out: 2148 address. Clobbers: none."""
            c = (((a & 0xFF) | ((a >> 1) & 0x100)) << 1) | n
            if fault and fault[0] == "a":
                c = c & ~(1 << fault[1]) | (fault[2] << fault[1])
            return c

        def nibble(self, a, n):
            """In: CPU address, nibble. Out: data pins. Clobbers: none."""
            v = self.cells[self.cell(a, n)]
            if fault and fault[0] == "d":
                v = v & ~(1 << fault[1]) | (fault[2] << fault[1])
            return v

        def __getitem__(self, a):
            """In: address or slice. Out: byte(s). Clobbers: low."""
            if isinstance(a, slice) or a >= 0x8000:
                return super().__getitem__(a)
            self.low += 1
            return self.nibble(a, 0) | self.nibble(a, 1) << 4

        def __setitem__(self, a, v):
            """In: address, byte. Out: none. Clobbers: cells, low."""
            if a >= 0x8000:
                return
            self.low += 1
            self.cells[self.cell(a, 0)] = v & 15    # board order: low first
            self.cells[self.cell(a, 1)] = v >> 4
    return Faulty


def run(fault=None):
    """
    Purpose : Reset and run until a result.
    Inputs  : fault (see faulty).
    Outputs : (result string, Board).
    Clobbers: nothing.
    """
    b = Board(ROM, faulty(fault))
    ok = b.run(until=lambda: b.cpu.pc in FAILS or "PASS\r\n" in b.bus.out,
               timeout=1e6)
    if not ok:
        return "NO RESULT", b
    return FAILS.get(b.cpu.pc, "PASS"), b


def serial_tests(b):
    """
    Purpose : Echo every byte value with random gaps and baud error, then check
              that short pulses on RXD are ignored.
    Inputs  : b - Board idling in the echo loop.
    Outputs : True if all passed; prints one line per test.
    Clobbers: b.
    """
    random.seed(2)
    ok = True
    for err in (-0.03, 0.0, 0.03):
        bad = []
        for c in [x for x in range(1, 256) if x != 0x0A]:   # NUL, LF dropped
            b.run(us=random.randrange(50, 2000))
            b.mark = len(b.bus.out)
            b.send(chr(c), bit_us=BIT_US * (1 + err))
            b.run(us=5000)
            if b.bus.out[b.mark:] != chr(c):
                bad.append(c)
        print(f"echo of 254 byte values, sender bit time {err:+.0%}: "
              f"{254 - len(bad)} right")
        ok = ok and not bad
    b.mark = len(b.bus.out)
    for i in range(50):
        b.run(us=random.randrange(500, 2000))
        t = b.bus.now() + 10
        b.bus.frames.append((t, [0] + [1] * 9, 8.0))        # 8 us low pulse
        b.run(us=1500)
    noise = b.bus.out[b.mark:]
    print(f"50 pulses of 8 us on RXD: {len(noise)} bytes seen")
    return ok and not noise


def main():
    """
    Purpose : Run the clean case and every single stuck fault.
    Inputs  : none.
    Outputs : stdout report; exit status 1 on any unexpected result.
    Clobbers: nothing.
    """
    res, b = run()
    t = b.bus.now()
    b.mark = len(b.bus.out)
    b.send("Hello, 6502!")
    b.run(us=600000)
    echo = b.bus.out[b.mark:]
    ok = res == "PASS" and echo == "Hello, 6502!" and b.bus.out.startswith("PASS")
    print(f"no fault: {res} after {t / 1000:.0f} ms, echo {echo!r}, "
          f"idle at ${b.cpu.pc:04X}")
    ok = serial_tests(b) and ok and not b.bus.framing_errors
    ok = ok and b.cpu.pc >> 8 == 0xFD
    faults = [("d", p, v) for p in range(4) for v in (0, 1)]
    faults += [("a", line, v) for line in range(10) for v in (0, 1)]
    missed = [f for f in faults if run(f)[0] != "FAIL RAM"]
    print(f"injected faults: {len(faults)}, caught by RAM test: "
          f"{len(faults) - len(missed)}, missed: {missed}")
    sys.exit(0 if ok and not missed else 1)


if __name__ == "__main__":
    main()
