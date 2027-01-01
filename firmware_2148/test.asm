; =============================================================================
; test.asm  --  power-on self test ROM for the nibble6502 2148 board (2716)
; Version : 3.0
; Copyright (c) 2026 Vincent Crabtree.  MIT License, see LICENSE.
; https://github.com/VinCBR900/Nibble6502
; Usage   : asm65c02 test.asm -o test.bin -r $F800-$FFFF     (see Makefile)
;           Tests RAM, stack/BRK and code run from RAM.  On a pass it sends
;           "PASS" at 9600 8N1 and then echoes what is typed.
;           The result also shows on 2716 pins 19/22/23 (A10/A9/A8) while the
;           CPU sits in its final loop:
;             A10 A9 A8
;              1   0  1   PASS                     ($FDxx)
;              0   1  0   RAM pattern test failed  ($FA00)
;              0   1  1   stack / BRK failed       ($FB00)
;              1   1  0   run-from-RAM failed      ($FE00)
; History : 1.0  2026-12-29  First release.
;           2.0  2026-12-30  Map for hardware 2.0 (A8 ignored, pages 0 and 2),
;                            serial report and echo, asm65c02 syntax.
;           2.1  2026-12-31  Copyright, licence and repository URL added.
;           3.0  2027-01-01  2148 / 6502A board: RXACT added, cleared before
;                            the BRK test.
; =============================================================================
         .opt proc6502

RAMRUN   = $40              ; where the RAM-resident routine is copied
CELL     = $60              ; scratch byte used by the RAM routine
WANT     = $62              ; expected value
PAGEX    = $1D              ; page 2 pattern differs from page 0 by this
RXBUF    = $6B              ; serial receive buffer
TXTMP    = $6C              ; serial transmit scratch
RXACT    = $6D              ; serial receive in progress (bit 7)
BRKSEEN  = $6E              ; counts BRK interrupts
BREAKKEY = 0
LINEMAX  = 0
TESTBRK  = 1

         .ORG $F800
         .include "serial.asm"

; -----------------------------------------------------------------------------
; RESET   : run all tests.
; Inputs  : none.
; Outputs : ends in one of the loops listed in the header.
; Clobbers: A, X, Y, S, all RAM.
; -----------------------------------------------------------------------------
RESET:   SEI
         CLD

; -----------------------------------------------------------------------------
; MARCH   : fill then verify pages 0 and 2 (all 512 bytes) with four seeds,
;           using registers only.
; Inputs  : none.
; Outputs : falls through, or jumps to FAIL_RAM.
; Clobbers: A, X, Y, all RAM.
; -----------------------------------------------------------------------------
MARCH:   LDY #3
M_SEED:  LDX #0
M_FILL:  TXA
         EOR SEEDS,Y
         STA $00,X
         EOR #PAGEX
         STA $0200,X
         INX
         BNE M_FILL
M_CHK:   TXA
         EOR SEEDS,Y
         CMP $00,X
         BNE TO_RAM
         EOR #PAGEX
         CMP $0200,X
         BNE TO_RAM
         INX
         BNE M_CHK
         DEY
         BPL M_SEED
         BMI STACK
TO_RAM:  JMP FAIL_RAM

; -----------------------------------------------------------------------------
; STACK   : push/pull, nested JSR, BRK/RTI (three writes in a row).  RXD must
;           be idle, as it is with nothing connected.
; Inputs  : RAM good.
; Outputs : falls through, or jumps to FAIL_STK.
; Clobbers: A, X, S, BRKSEEN, RXACT, stack.
; -----------------------------------------------------------------------------
STACK:   LDX #$FF
         TXS
         LDA #$5A
         PHA
         LDA #$A5
         PHA
         PLA
         CMP #$A5
         BNE TO_STK
         PLA
         CMP #$5A
         BNE TO_STK
         JSR SUB1
         CPX #$C3
         BNE TO_STK
         LDA #0
         STA BRKSEEN
         STA RXACT           ; the handler must see a first entry
         BRK
         .DB $EA             ; BRK skips this byte
         LDA BRKSEEN
         CMP #1
         BNE TO_STK
         TSX
         CPX #$FF
         BEQ RAMEXEC
TO_STK:  JMP FAIL_STK

; -----------------------------------------------------------------------------
; RAMEXEC : copy a routine to RAM and call it with 256 values.
;           Code in RAM has A13 = 0, which holds TXD low, so each call is
;           followed by a wait in ROM to keep the TXD filter charged.
; Inputs  : RAM good.
; Outputs : jumps to PASS or FAIL_EXEC.
; Clobbers: A, X, Y, $40-$62, stack.
; -----------------------------------------------------------------------------
RAMEXEC: LDY #RAMEND-RAMSRC-1
R_COPY:  LDA RAMSRC,Y
         STA RAMRUN,Y
         DEY
         BPL R_COPY
         LDX #0
R_LOOP:  TXA
         JSR RAMRUN          ; returns Y = X+1
         DEY
         STX WANT
         CPY WANT
         BNE TO_EXE
         LDY #20             ; 100 cycles with A13 = 1
R_WAIT:  DEY
         BNE R_WAIT
         INX
         BNE R_LOOP
         JMP PASS
TO_EXE:  JMP FAIL_EXEC

; -----------------------------------------------------------------------------
; RAMSRC  : position independent, runs at RAMRUN.
; Inputs  : A = value.
; Outputs : Y = value+1.
; Clobbers: Y, flags, CELL.
; -----------------------------------------------------------------------------
RAMSRC:  STA CELL            ; write, then opcode fetch from RAM
         INC CELL            ; read-modify-write
         LDY CELL
         RTS
RAMEND:

; -----------------------------------------------------------------------------
; SUB1    : nested subroutine check.  In: nothing.  Out: X = $C3.
;           Clobbers: X, flags.
; -----------------------------------------------------------------------------
SUB1:    JSR SUB2
         INX
         RTS

; -----------------------------------------------------------------------------
; SUB2    : In: nothing.  Out: X = $C2.  Clobbers: X, flags.
; -----------------------------------------------------------------------------
SUB2:    LDX #$C2
         RTS

; -----------------------------------------------------------------------------
; NMI     : In: nothing.  Out: nothing.  Clobbers: nothing.
; -----------------------------------------------------------------------------
NMI:     RTI

SEEDS:   .DB $00,$FF,$55,$AA
MSG:     .DB "PASS",13,10,0

; -----------------------------------------------------------------------------
; Result loops : A10..A8 identify the result (see header).
; Inputs: nothing.  Outputs: never return.  Clobbers: nothing.
; -----------------------------------------------------------------------------
         .ORG $FA00
FAIL_RAM:  JMP FAIL_RAM
         .ORG $FB00
FAIL_STK:  JMP FAIL_STK

; -----------------------------------------------------------------------------
; PASS    : report on the serial port, then echo received characters.
; Inputs  : all tests passed.
; Outputs : never returns; idles in ECHO.
; Clobbers: A, X, Y.
; -----------------------------------------------------------------------------
         .ORG $FD00
PASS:    JSR SER_INIT
         LDX #0
P_MSG:   LDA MSG,X
         BEQ ECHO
         JSR SER_PUT
         INX
         BNE P_MSG
ECHO:    LDA RXBUF
         BEQ ECHO
         JSR SER_GET
         JSR SER_PUT
         JMP ECHO

         .ORG $FE00
FAIL_EXEC: JMP FAIL_EXEC

         .ORG $FFFA
         .DW NMI
         .DW RESET
         .DW SER_IRQ
