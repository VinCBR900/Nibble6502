; =============================================================================
; board.asm  --  nibble6502 additions to pBASIC, placed below the interpreter
; Version : 3.0
; Copyright (c) 2026 Vincent Crabtree.  MIT License, see LICENSE.
; https://github.com/VinCBR900/Nibble6502
; Usage   : .include at the end of pBASIC65c02.asm.  Fills $F800-$FBFF with the
;           serial driver, the demo loader, the break handler and the demo.
; History : 1.0  2026-12-30  First release.
;           1.1  2026-12-31  Copyright, licence and repository URL added.
;           3.0  2027-01-01  Copy for the 2148 / 6502A board; no code change.
; =============================================================================
         .ORG $F800
         .include "serial.asm"

; -----------------------------------------------------------------------------
; DEMO_LOAD : copy the demo program to the program store, then go to the prompt.
;             Entered by JMP from INIT.
; Inputs    : none.
; Outputs   : PROG.. holds the demo, PE = one past it.  Continues at MAIN.
; Clobbers  : A, X, Y, T0, PE, flags.
; -----------------------------------------------------------------------------
DEMO_LOAD:
         LDA #<DEMO
         STA T0
         LDA #>DEMO
         STA T0+1
         LDX #PE-IP
         JSR PROG2X              ; PE = PROG
         LDY #0
DL_LP:   LDA (T0),Y
         STA (PE),Y
         INC T0
         BNE DL_DST
         INC T0+1
DL_DST:  INC PE
         BNE DL_END
         INC PE+1
DL_END:  LDA T0
         CMP #<DEMO_END
         BNE DL_LP
         LDA T0+1
         CMP #>DEMO_END
         BNE DL_LP
         JMP MAIN

; -----------------------------------------------------------------------------
; BREAKTO   : Ctrl-C handler, entered by JMP from SER_IRQ.
; Inputs    : none.
; Outputs   : new line, then the prompt.  Program store is unchanged.
; Clobbers  : A, X, S, flags.
; -----------------------------------------------------------------------------
BREAKTO:
         LDX #HWSTACK
         TXS
         JSR PRNL
         JMP MAIN

         .include "demo.asm"
BOARD_END:
