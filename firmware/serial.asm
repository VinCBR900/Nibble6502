; =============================================================================
; serial.asm  --  bit-banged 9600 8N1 serial port for the nibble6502 board
; Version : 1.1
; Copyright (c) 2026 Vincent Crabtree.  MIT License, see LICENSE.
; https://github.com/VinCBR900/Nibble6502
; Usage   : .include from a ROM source (see pBASIC65c02.asm, test.asm).
;           RXD is wired to /IRQ and reads back on bit 7 of PORT; TXD is bit 0
;           written to PORT.  CPU clock 1 MHz, 104 cycles per bit.
;           Define before including:
;             RXBUF    zero-page byte, received character (0 = none)
;             TXTMP    zero-page byte, transmit scratch
;             BREAKKEY 1 = Ctrl-C jumps to BREAKTO, 0 = Ctrl-C is just data
;             LINEMAX  0 = none, else SER_GET limits a line to LINEMAX chars
;                      (needs IBUF, and X = next IBUF index at the call)
;             TESTBRK  1 = count interrupts with RXD high (BRK) in BRKSEEN
;           Timed loops write no RAM (RAM write cycles are stretched by
;           0.5 us) and must not cross a page boundary.
;           Half duplex: SER_PUT masks interrupts while it sends, so a
;           character that arrives during transmission is lost or garbled.
; History : 1.0  2026-12-30  First release.
;           1.1  2026-12-31  Copyright, licence and repository URL added.
; =============================================================================
PORT    = $8000
BITLOOP = 18                    ; delay count giving 104 cycles per bit

; -----------------------------------------------------------------------------
; SER_IRQ  : receive one byte; entered on the start bit (/IRQ low).
;            Samples the middle of each bit.
; Inputs   : RXD on PORT bit 7.
; Outputs  : RXBUF = byte (an unread byte is overwritten).
;            If BREAKKEY and the byte is Ctrl-C: jumps to BREAKTO with
;            interrupts enabled and does not return.
; Clobbers : nothing (uses 5 bytes of stack including the interrupt frame).
; -----------------------------------------------------------------------------
SER_IRQ:
        PHA
        TXA
        PHA
        BIT PORT                ; line already high again: not a start bit
        BMI SI_NONE
        LDA #$80                ; marker bit ends the loop after 8 samples
        LDX #24                 ; start edge to middle of bit 0 = 1.5 bits
        NOP
        NOP
SI_DLY: DEX                     ; sample to sample: 104 cycles
        BNE SI_DLY
        LDX PORT
        CPX #$80                ; C = line level
        ROR             ; A
        BCS SI_END
        LDX #BITLOOP
        BNE SI_DLY              ; always taken
SI_END: BIT PORT                ; wait for the line to go high (stop bit)
        BPL SI_END
        .IF BREAKKEY
        CMP #$03
        BNE SI_KEEP
        LDA #0
        STA RXBUF
        CLI
        JMP BREAKTO             ; BREAKTO must reset the stack
SI_KEEP:
        .ENDIF
        STA RXBUF
SI_OUT: PLA
        TAX
        PLA
        RTI
SI_NONE:
        .IF TESTBRK
        INC BRKSEEN
        .ENDIF
        JMP SI_OUT

; -----------------------------------------------------------------------------
; SER_INIT : set the line idle, empty the receive buffer, enable receive.
; Inputs   : none.
; Outputs  : TXD high for at least one character time; interrupts enabled.
; Clobbers : A, X, Y, flags.
; -----------------------------------------------------------------------------
SER_INIT:
        LDA #1
        STA PORT                ; TXD idle (mark)
        LDA #0
        STA RXBUF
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
; SER_PUT  : send one byte.  Interrupts are masked while it sends.
; Inputs   : A = byte.
; Outputs  : 10 bits on TXD.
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
        SEI
        LDX #0
        STX PORT                ; start bit
        LDX #9                  ; 8 data bits and the stop bit
        SEC                     ; shifts in behind the data as the stop bit
        BIT TXTMP               ; 3-cycle pad
SP_BIT: LDY #BITLOOP
SP_DLY: DEY
        BNE SP_DLY
        NOP
        STA PORT                ; bit 0 goes to TXD
        ROR             ; A
        DEX
        BNE SP_BIT
        LDY #20                 ; hold the stop bit
SP_END: DEY
        BNE SP_END
        PLA
        TAY
        PLA
        TAX
        PLA
        PLP
        RTS
