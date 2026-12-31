"""
File    : bench.py
Version : 1.1
Copyright (c) 2026 Vincent Crabtree.  MIT License, see LICENSE.
https://github.com/VinCBR900/Nibble6502
Purpose : Instruction-level model (py65) of the nibble6502 board with a serial
          terminal on RXD/TXD.  Time is in microseconds: one per CPU cycle plus
          0.5 for every RAM write (the stretched write cycle).
Usage   : imported by test_basic.py and verify.py      (pip install py65)
History : 1.0  2026-12-30  First release.
          1.1  2026-12-31  Copyright, licence and repository URL added.
"""
import random

from py65.devices.mpu6502 import MPU

BIT_US = 1e6 / 9600
IRQ_OFF = 0x04


class Bus:
    """512-byte RAM (A8 ignored), serial port, 2K ROM, as decoded on the board."""

    def __init__(self, rom):
        """
        Purpose : Build the memory map.
        Inputs  : rom - 2048-byte image.
        Outputs : none.
        Clobbers: self.
        """
        assert len(rom) == 2048
        self.rom = rom
        self.ram = [random.randrange(256) for _ in range(512)]
        self.extra = 0.0                    # stretched-write time, us
        self.cpu = None
        self.frames = []                    # queued input: (t0, bits, bit_us)
        self.k = 0
        self.txd = 1
        self.out = ""                       # decoded TXD characters
        self.framing_errors = 0
        self.rx_t0 = None                   # start of the frame being decoded

    def now(self, offset=0):
        """In: cycles into the current instruction. Out: time us. Clobbers: none."""
        return self.cpu.processorCycles + offset + self.extra

    def rxd(self, t):
        """In: time us. Out: RXD level. Clobbers: k (time must not go back)."""
        f, k = self.frames, self.k
        while k < len(f) and t >= f[k][0] + 10 * f[k][2]:
            k += 1
        self.k = k
        if k == len(f) or t < f[k][0]:
            return 1
        return f[k][1][int((t - f[k][0]) // f[k][2])]

    def decode(self, t):
        """
        Purpose : Take the samples due by time t from TXD (9600 8N1).
        Inputs  : t - time us.
        Outputs : appends to self.out.
        Clobbers: rx_t0, rx_n, rx_byte, framing_errors.
        """
        while self.rx_t0 is not None and self.rx_t0 + (1.5 + self.rx_n) * BIT_US <= t:
            if self.rx_n < 8:
                self.rx_byte |= self.txd << self.rx_n
                self.rx_n += 1
            else:
                if self.txd:
                    self.out += chr(self.rx_byte)
                else:
                    self.framing_errors += 1
                self.rx_t0 = None

    def __getitem__(self, a):
        """In: address or slice. Out: byte(s). Clobbers: decoder state."""
        if isinstance(a, slice):
            return [self[i] for i in range(*a.indices(0x10000))]
        if a >= 0xC000:
            return self.rom[a & 0x7FF]
        if a >= 0x8000:                     # D7 = RXD, D0-D6 not driven
            return (self.rxd(self.now(3)) << 7) | random.randrange(128)
        if a >= 0x4000:
            return 0xFF                     # RAM reads need A14 = 0
        return self.ram[(a & 0xFF) | ((a >> 1) & 0x100)]

    def __setitem__(self, a, v):
        """In: address, byte. Out: none. Clobbers: RAM, TXD, extra."""
        if a >= 0xC000:
            return
        if a >= 0x8000:
            t = self.now(4)
            self.decode(t)
            if self.txd and not v & 1 and self.rx_t0 is None:
                self.rx_t0, self.rx_n, self.rx_byte = t, 0, 0
            self.txd = v & 1
            return
        self.ram[(a & 0xFF) | ((a >> 1) & 0x100)] = v
        self.extra += 0.5


class Board:
    """CPU plus Bus plus terminal helpers."""

    def __init__(self, rom, bus_class=Bus):
        """In: 2048-byte ROM image, bus model. Out: none. Clobbers: self."""
        self.bus = bus_class(rom)
        self.cpu = MPU(memory=self.bus)
        self.bus.cpu = self.cpu
        self.cpu.pc = self.bus[0xFFFC] | self.bus[0xFFFD] << 8
        self.cpu.p |= IRQ_OFF
        self.min_sp = 0xFF
        self.mark = 0                       # output consumed by expect()

    def run(self, us=None, until=None, timeout=5e6):
        """
        Purpose : Run the CPU.
        Inputs  : us - run this long; or until - predicate, checked every 64
                  instructions, with timeout us.
        Outputs : True, or False on timeout.
        Clobbers: CPU, bus, min_sp.
        """
        cpu, bus = self.cpu, self.bus
        end = bus.now() + (us if until is None else timeout)
        n = 0
        while True:
            if not cpu.p & IRQ_OFF and not bus.rxd(bus.now()):
                cpu.irq()
            cpu.step()
            if cpu.sp < self.min_sp and n > 8:
                self.min_sp = cpu.sp
            n += 1
            if not n & 63:
                t = bus.now()
                bus.decode(t)
                if until is not None and until():
                    return True
                if t >= end:
                    return until is None

    def expect(self, text, timeout=5e6):
        """In: text, timeout us. Out: output up to it. Clobbers: mark. Raises."""
        if not self.run(until=lambda: text in self.bus.out[self.mark:], timeout=timeout):
            raise AssertionError(f"no {text!r} in {self.bus.out[self.mark:]!r}")
        i = self.bus.out.index(text, self.mark) + len(text)
        got, self.mark = self.bus.out[self.mark:i], i
        return got

    def send(self, text, char_gap=30000, line_gap=0, bit_us=BIT_US):
        """
        Purpose : Queue characters on RXD.
        Inputs  : text; gaps in us between characters and extra after CR;
                  bit_us - sender's bit time.
        Outputs : time the last stop bit ends.
        Clobbers: bus.frames.
        """
        f = self.bus.frames
        t = max(self.bus.now() + 2000, f[-1][0] + 10 * f[-1][2] if f else 0)
        for c in text:
            b = ord(c)
            f.append((t, [0] + [(b >> i) & 1 for i in range(8)] + [1], bit_us))
            t += 10 * bit_us + char_gap + (line_gap if c == "\r" else 0)
        return t

    def line(self, text, timeout=5e6, **kw):
        """In: command without CR. Out: all output up to the next prompt."""
        self.send(text + "\r", **kw)
        return self.expect("\n> ", timeout)
