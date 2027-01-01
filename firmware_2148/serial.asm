; =============================================================================
; serial.asm  --  9600 8N1 serial port for the nibble6502 2148 / 6502A board
; Version : 3.0
; Copyright (c) 2026 Vincent Crabtree.  MIT License, see LICENSE.
; https://github.com/VinCBR900/Nibble6502
; Credit  : receiving with the interrupt line alone is a technique shown in the
;           serial driver of the VCF Midwest 12 badge (hardware Lee Hart,
;           software Daryl Rictor).  The code here is written new for the NMOS
;           6502 and this board.
; Usage   : .include from a ROM source placed at $F800 or above (see
;           pBASIC65c02.asm, test.asm).  The board has no serial port chip,
;           latch or input buffer:
;             RXD  is wired to /IRQ.  The level is read by opening an
;                  interrupt window: if RXD is low an interrupt is taken.
;             TXD  is address line A13 through an RC filter.  The code runs at
;                  $F8xx (A13 = 1, line idle).  To send a 0 it runs the bit
;                  delay in the mirror $2000 lower (A13 = 0), so the ROM must
;                  mirror there, as a 2716 does.
;           CPU clock 1 MHz, 104 cycles per bit.
;           Define before including:
;             RXBUF    zero-page byte, received character (0 = none)
;             TXTMP    zero-page byte, transmit scratch
;             RXACT    zero-page byte, bit 7 set while receiving; must be 0
;                      when interrupts are first enabled (SER_INIT does it)
;             BREAKKEY 1 = Ctrl-C jumps to BREAKTO, 0 = Ctrl-C is just data
;             LINEMAX  0 = none, else SER_GET limits a line to LINEMAX chars
;                      (needs IBUF, and X = next IBUF index at the call)
;             TESTBRK  1 = count interrupts that find RXD high (BRK) in BRKSEEN
;           Timed loops must not cross a page boundary.  The transmit loop
;           must not touch RAM, as a RAM address pulls A13 low.
;           Half duplex: SER_PUT masks interrupts while it sends, so a
;           character that arrives during transmission is lost or garbled.
; History : 1.0  2026-12-30  First release (firmware/serial.asm).
;           1.1  2026-12-31  Copyright, licence and repository URL added.
;           3.0  2027-01-01  2148 / 6502A board: receive by interrupt only,
;                            transmit on A13.
; =============================================================================
MIRROR  = $2000                 ; A13: $F8xx - MIRROR reads the same ROM

; -----------------------------------------------------------------------------
; SER_IRQ  : receive one byte; entered on the start bit (/IRQ low).  Each
;            sample is a window: SEC, CLI, NOP, SEI.  If RXD is low the NMOS
;            6502 takes an interrupt after the NOP; that second entry (SI_LOW)
;            clears C in the saved flags.  So C = RXD after the window.
;            Samples the middle of each bit.
; Inputs   : RXD on /IRQ.  RXACT bit 7 says which kind of entry this is.
; Outputs  : RXBUF = byte (an unread byte is overwritten).
;            If BREAKKEY and the byte is Ctrl-C: jumps to BREAKTO with
;            interrupts enabled and does not return.
; Clobbers : nothing (uses 8 bytes of stack including both interrupt frames).
; -----------------------------------------------------------------------------
SER_IRQ:
        BIT RXACT               ; inside a sample window?
        BMI SI_LOW
        PHA
        TXA
        PHA
        LDA #$80
        STA RXACT
        SEC                     ; start check: is RXD still low?
        CLI
        NOP
        SEI
        BCS SI_NONE             ; no: noise on the line, or a BRK
        LDA #$80                ; marker bit ends the loop after 8 samples
        STA RXBUF
        LDX #15                 ; first sample 1.5 bits after the start edge
SI_1ST: DEX
        BNE SI_1ST
        NOP
SI_BIT: SEC                     ; sample: C = level of RXD
        CLI
        NOP                     ; interrupted here if RXD is low
        SEI
        BCC SI_GOT              ; low: SI_LOW has already used the time
        LDX #6                  ; high: spend the same 30 cycles
SI_EQ:  DEX
        BNE SI_EQ
SI_GOT: ROR RXBUF
        BCS SI_STOP             ; the marker fell out: 8 bits are in
        LDX #10                 ; sample to sample: 104 cycles
SI_WT:  DEX
        BNE SI_WT
        NOP
        BCC SI_BIT              ; always taken
SI_STOP: SEC                    ; wait for the line to be high (stop bit)
        CLI
        NOP
        SEI
        BCC SI_STOP
        LSR RXACT               ; clears bit 7
        .IF BREAKKEY
        LDA RXBUF
        CMP #$03
        BNE SI_OUT
        LDA #0
        STA RXBUF
        CLI
        JMP BREAKTO             ; BREAKTO must reset the stack
        .ENDIF
SI_OUT: PLA
        TAX
        PLA
        RTI
SI_NONE:
        LSR RXACT               ; leaves C = 0
        .IF TESTBRK
        INC BRKSEEN
        .ENDIF
        BCC SI_OUT              ; always taken
SI_LOW: PLA                     ; flags saved by the interrupt in the window
        AND #$FE                ; C = 0: RXD is low
        ORA #$04                ; I = 1: no further interrupt after RTI
        PHA
        RTI

; -----------------------------------------------------------------------------
; SER_INIT : empty the receive buffer, wait, enable receive.  TXD is idle all
;            the while because the code runs with A13 = 1.
; Inputs   : none.
; Outputs  : RXBUF = 0, RXACT = 0, interrupts enabled.
; Clobbers : A, X, Y, flags.
; -----------------------------------------------------------------------------
SER_INIT:
        LDA #0
        STA RXBUF
        STA RXACT
        LDX #4                  ; about 5 ms so the terminal can resynchronise
        LDY #0
SN_DLY: DEY
        BNE SN_DLY
        DEX
        BNE SN_DLY
        CLI
        RTS

; -----------------------------------------------------------------------------
; SER_GET  : wait for a received byte.  Line feeds are discarded.
; Inputs   : RXBUF.  If LINEMAX: X = next IBUF index.
; Outputs  : A = byte.  If LINEMAX and the line is full, only CR is returned.
; Clobbers : flags.
; -----------------------------------------------------------------------------
SER_GET:
        LDA RXBUF
        BEQ SER_GET
        PHA
        LDA #0
        STA RXBUF
        PLA
        CMP #$0A                ; terminals that send CR LF
        BEQ SER_GET
        .IF LINEMAX
        CPX #IBUF+LINEMAX
        BCC SG_OK
        CMP #$0D
        BNE SER_GET             ; line full: drop all but CR
SG_OK:
        .ENDIF
        RTS

; -----------------------------------------------------------------------------
; SER_PUT  : send one byte on A13.  Interrupts are masked while it sends.
;            Each bit starts with a JMP into the half of the memory map that
;            has the wanted A13 level, where the same delay loop runs.
;            A bit is 104 cycles for a 0 and 105 for a 1.
; Inputs   : A = byte.
; Outputs  : 10 bits on TXD; TXD left at 1.
; Clobbers : TXTMP only; A, X, Y and flags are preserved.
; -----------------------------------------------------------------------------
SER_PUT:
        PHP
        PHA
        STA TXTMP
        TXA
        PHA
        TYA
        PHA
        LDA TXTMP
        SEI                     ; as late as possible: Ctrl-C can get in above
        LDX #10                 ; start bit, 8 data bits, stop bit
        CLC                     ; C = bit to send, the start bit first
SP_BIT: BCS SP_ONE
        JMP SP_WAIT-MIRROR      ; 0: A13 low
SP_ONE: JMP SP_WAIT             ; 1: A13 high
SP_WAIT: LDY #17
SP_DLY: DEY
        BNE SP_DLY
        NOP
        NOP
        SEC                     ; shifts in behind the data as the stop bit
        ROR             ; A
        DEX
        BNE SP_BIT              ; relative, so it stays in the same half
        PLA                     ; the stop bit left us in the upper half
        TAY
        PLA
        TAX
        PLA
        PLP
        RTS
