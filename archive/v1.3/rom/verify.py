"""
File    : verify.py
Version : 1.0
Purpose : Run test.bin on an instruction-level 6502 (py65) with the board's
          memory map, clean and with injected RAM faults.
Usage   : python3 verify.py            (pip install py65; assemble first)
History : 1.0  2026-12-29  First release.
"""
import os
import sys

from py65.devices.mpu6502 import MPU

ROM = open(os.path.join(os.path.dirname(os.path.abspath(__file__)),
                        "test.bin"), "rb").read()
RESULTS = {0xFD00: "PASS", 0xFA00: "FAIL RAM", 0xFB00: "FAIL STACK",
           0xFE00: "FAIL EXEC"}


class Bus:
    """512-byte nibble RAM mirrored below $8000, 2K ROM mirrored above."""

    def __init__(self, fault=None):
        """
        Purpose : Build the memory map.
        Inputs  : fault None, ("dstuck", bit, v), ("astuck", line, v)
                  or ("nsel", v).
        Outputs : none.
        Clobbers: self.
        """
        self.cells = [0x5] * 1024          # 1K x 4, nibble address
        self.fault = fault
        self.rom_writes = 0

    def nib(self, addr, n):
        """In: CPU address, nibble 0/1. Out: cell index. Clobbers: nothing."""
        a, f = addr & 0x1FF, self.fault
        if f and f[0] == "astuck":
            a = a & ~(1 << f[1]) | (f[2] << f[1])
        if f and f[0] == "nsel":
            n = f[1]
        return a * 2 + n

    def __getitem__(self, addr):
        """In: address or slice. Out: byte(s). Clobbers: nothing."""
        if isinstance(addr, slice):
            return [self[i] for i in range(*addr.indices(0x10000))]
        if addr & 0x8000:
            return ROM[addr & 0x7FF]
        v = self.cells[self.nib(addr, 0)] | self.cells[self.nib(addr, 1)] << 4
        if self.fault and self.fault[0] == "dstuck":
            v = v & ~(1 << self.fault[1]) | (self.fault[2] << self.fault[1])
        return v

    def __setitem__(self, addr, v):
        """In: address, byte. Out: none. Clobbers: cells or rom_writes."""
        if addr & 0x8000:
            self.rom_writes += 1
            return
        self.cells[self.nib(addr, 1)] = v >> 4      # board order: high first
        self.cells[self.nib(addr, 0)] = v & 15


def run(fault=None, limit=200000):
    """
    Purpose : Reset the CPU and run until a result loop.
    Inputs  : fault (see Bus), limit (instructions).
    Outputs : (result string, instructions, bus, cycles).
    Clobbers: nothing.
    """
    bus = Bus(fault)
    cpu = MPU(memory=bus)
    cpu.pc = bus[0xFFFC] | bus[0xFFFD] << 8
    for i in range(limit):
        if cpu.pc in RESULTS:
            return RESULTS[cpu.pc], i, bus, cpu.processorCycles
        cpu.step()
    return "NO RESULT", limit, bus, cpu.processorCycles


def main():
    """
    Purpose : Run the clean case and every single stuck fault.
    Inputs  : none.
    Outputs : stdout report; exit status 1 on any unexpected result.
    Clobbers: nothing.
    """
    res, n, bus, cyc = run()
    print(f"no fault: {res}, {n} instructions, {cyc} cycles, "
          f"ROM writes {bus.rom_writes}")
    ok = res == "PASS" and bus.rom_writes == 0
    faults = [("dstuck", b, v) for b in range(8) for v in (0, 1)]
    faults += [("astuck", a, v) for a in range(9) for v in (0, 1)]
    faults += [("nsel", v) for v in (0, 1)]
    missed = [f for f in faults if run(f)[0] != "FAIL RAM"]
    print(f"injected faults: {len(faults)}, caught by RAM test: "
          f"{len(faults) - len(missed)}, missed: {missed}")
    sys.exit(0 if ok and not missed else 1)


if __name__ == "__main__":
    main()
