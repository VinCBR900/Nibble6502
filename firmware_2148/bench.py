"""
File    : bench.py
Version : 3.0
Copyright (c) 2026 Vincent Crabtree.  MIT License, see LICENSE.
https://github.com/VinCBR900/Nibble6502
Purpose : Instruction-level model (py65) of the nibble6502 2148 / 6502A board
          with a serial terminal on RXD/TXD.  Time is in microseconds, one per
          CPU cycle (no cycle is stretched).
          RXD is /IRQ only, polled as an NMOS 6502 does it: during the next to
          last cycle of an instruction, and CLI, SEI and PLP take effect one
          instruction late.  TXD is address line A13 through an RC filter into
          a receiver with one threshold.  A13 is modelled per instruction: its
          RAM accesses are low, its other cycles take bit 13 of its address.
Usage   : imported by test_basic.py and verify.py      (pip install py65)
History : 1.0  2026-12-30  First release (firmware/bench.py).
          1.1  2026-12-31  Copyright, licence and repository URL added.
          3.0  2027-01-01  2148 / 6502A board.
"""
import math
import random

from py65.devices.mpu6502 import MPU

BIT_US = 1e6 / 9600
IRQ_OFF = 0x04
LATE_I = (0x58, 0x78, 0x28)             # CLI, SEI, PLP
TAU_US = 22.0                           # 10 k and 2.2 nF
THRESHOLD = 0.35                        # of VOH: about 1.4 V


class Bus:
    """512-byte RAM (A8 ignored) below $8000, 2K ROM above, TXD filter."""

    def __init__(self, rom, tau=TAU_US, th=THRESHOLD):
        """
        Purpose : Build the memory map and the TXD filter.
        Inputs  : rom - 2048-byte image; tau - filter time constant, us;
                  th - receiver threshold, fraction of the high level.
        Outputs : none.
        Clobbers: self.
        """
        assert len(rom) == 2048
        self.rom = rom
        self.ram = [random.randrange(256) for _ in range(512)]
        self.cpu = None
        self.low = 0                        # RAM accesses, this instruction
        self.frames = []                    # queued input: (t0, bits, bit_us)
        self.k = 0
        self.tau, self.th = tau, th
        self.v = 1.0                        # filtered TXD, 0..1
        self.vmin = 1.0                     # lowest level with no 0 being sent
        self.vmin_pc = 0                    # instruction at that moment
        self.pc = 0                         # instruction being filtered
        self.space_t = -1e9                 # last time the mirror was running
        self.t = 0.0                        # time the filter has reached
        self.txd = 1
        self.out = ""                       # decoded TXD characters
        self.framing_errors = 0
        self.rx_t0 = None                   # start of the frame being decoded

    def now(self):
        """In: nothing. Out: time us. Clobbers: nothing."""
        return float(self.cpu.processorCycles)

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

    def drive(self, level, n):
        """
        Purpose : Hold A13 at a level for n microseconds and filter it.
        Inputs  : level 0 or 1, n.
        Outputs : may change txd and start a frame.
        Clobbers: t, v, vmin, txd, decoder state.
        """
        if not n:
            return
        v = level + (self.v - level) * math.exp(-n / self.tau)
        new = int(v >= self.th)
        if new != self.txd:
            tc = self.t + self.tau * math.log((self.v - level) / (self.th - level))
            self.decode(tc)
            if not new and self.rx_t0 is None:
                self.rx_t0, self.rx_n, self.rx_byte = tc, 0, 0
            self.txd = new
        self.v = v
        self.t += n
        self.decode(self.t)
        if self.pc >= 0x8000 and not self.pc & 0x2000:
            self.space_t = self.t           # SER_PUT is sending a 0
        elif self.t - self.space_t > BIT_US and v < self.vmin:
            self.vmin, self.vmin_pc = v, self.pc

    def __getitem__(self, a):
        """In: address or slice. Out: byte(s). Clobbers: low."""
        if isinstance(a, slice):
            return [self[i] for i in range(*a.indices(0x10000))]
        if a >= 0x8000:
            return self.rom[a & 0x7FF]
        self.low += 1
        return self.ram[(a & 0xFF) | ((a >> 1) & 0x100)]

    def __setitem__(self, a, v):
        """In: address, byte. Out: none. Clobbers: RAM, low."""
        if a >= 0x8000:
            return
        self.low += 1
        self.ram[(a & 0xFF) | ((a >> 1) & 0x100)] = v


class Board:
    """CPU plus Bus plus terminal helpers."""

    def __init__(self, rom, bus_class=Bus, **kw):
        """In: 2048-byte ROM image, bus model, Bus options. Out: none."""
        self.bus = bus_class(rom, **kw)
        self.cpu = MPU(memory=self.bus)
        self.bus.cpu = self.cpu
        self.cpu.pc = self.bus[0xFFFC] | self.bus[0xFFFD] << 8
        self.cpu.p |= IRQ_OFF
        self.min_sp = 0xFF
        self.mark = 0                       # output consumed by expect()

    def interrupt(self):
        """
        Purpose : Enter the IRQ handler (the caller has decided it is due).
        Inputs  : CPU state.
        Outputs : 7 cycles: 2 fetches, 3 stack writes, 2 vector reads.
        Clobbers: stack, PC, I flag, min_sp.
        """
        cpu, bus = self.cpu, self.bus
        a13 = cpu.pc >> 13 & 1
        cpu.stPushWord(cpu.pc)
        cpu.stPush((cpu.p | cpu.UNUSED) & ~cpu.BREAK)
        cpu.p |= IRQ_OFF
        cpu.pc = bus[0xFFFE] | bus[0xFFFF] << 8
        cpu.processorCycles += 7
        bus.drive(a13, 2)
        bus.drive(0, 3)
        bus.drive(1, 2)
        self.min_sp = min(self.min_sp, cpu.sp)

    def step(self):
        """
        Purpose : Run one instruction, then take an interrupt if one is due.
        Inputs  : CPU state, RXD.
        Outputs : none.
        Clobbers: CPU, bus.
        """
        cpu, bus = self.cpu, self.bus
        pc, i_before, c0 = cpu.pc, cpu.p & IRQ_OFF, cpu.processorCycles
        op = bus[pc]
        bus.low, bus.pc = 0, pc
        cpu.step()
        n = cpu.processorCycles - c0
        low = min(bus.low, n)
        bus.drive(pc >> 13 & 1, n - low)
        bus.drive(0, low)
        masked = i_before if op in LATE_I else cpu.p & IRQ_OFF
        if not masked and not bus.rxd(bus.now() - 1.5):
            self.interrupt()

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
            self.step()
            if cpu.sp < self.min_sp and n > 8:
                self.min_sp = cpu.sp
            n += 1
            if not n & 63:
                if until is not None and until():
                    return True
                if bus.now() >= end:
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
