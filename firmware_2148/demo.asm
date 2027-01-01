; =============================================================================
; demo.asm  --  Mandelbrot demo program for pBASIC on the nibble6502 board
; Version : 3.0
; Copyright (c) 2026 Vincent Crabtree.  MIT License, see LICENSE.
; https://github.com/VinCBR900/Nibble6502
; Origin  : the showcase program in pBASIC65c02.asm, by the same author,
;           https://github.com/VinCBR900/65c02-Tiny-BASIC (MIT).
; Usage   : .include from board.asm.  DEMO_LOAD copies DEMO..DEMO_END to PROG.
;           Lines 620-860 of the pBASIC showcase with PRINT and GOTO cut to two
;           letters and most spaces removed: 287 of the 352 byte store.
;           Fixed point is scaled by 32, not 64 as in the showcase: at 64 the
;           squares overflow 16 bits and part of the picture is noise.
;           Stored as typed: <lineno_lo>,<lineno_hi>,text,CR.
; History : 1.0  2026-12-30  First release.
;           1.1  2026-12-31  Copyright, licence and repository URL added.
;           3.0  2027-01-01  Copy for the 2148 / 6502A board; no code change.
; =============================================================================
DEMO:
         .DB $6C,$02,"I=-32",CR                               ; 620 I=-32
         .DB $76,$02,"IF28<I GO860",CR                        ; 630 IF28<I GO860
         .DB $80,$02,"D=I",CR                                 ; 640 D=I
         .DB $8A,$02,"C=-60",CR                              ; 650 C=-60
         .DB $94,$02,"IF2<C GO830",CR                         ; 660 IF2<C GO830
         .DB $9E,$02,"A=C",CR                                 ; 670 A=C
         .DB $A8,$02,"B=D",CR                                 ; 680 B=D
         .DB $B2,$02,"E=0",CR                                 ; 690 E=0
         .DB $BC,$02,"N=1",CR                                 ; 700 N=1
         .DB $C6,$02,"IF16<N GO790",CR                        ; 710 IF16<N GO790
         .DB $D0,$02,"IF0<E GO770",CR                         ; 720 IF0<E GO770
         .DB $DA,$02,"T=(A*A/32)-(B*B/32)+C",CR               ; 730 T=(A*A/32)-(B*B/32)+C
         .DB $E4,$02,"B=2*A*B/32+D",CR                        ; 740 B=2*A*B/32+D
         .DB $EE,$02,"A=T",CR                                 ; 750 A=T
         .DB $F8,$02,"IF128<((A*A/32)+(B*B/32)) IF E=0 E=N",CR ; 760 IF128<((A*A/32)+(B*B/32)) IF E=0 E=N
         .DB $02,$03,"N=N+1",CR                               ; 770 N=N+1
         .DB $0C,$03,"IF N<17 GO710",CR                       ; 780 IF N<17 GO710
         .DB $16,$03,"IF0<E WR E+32",CR                       ; 790 IF0<E WR E+32
         .DB $20,$03,"IF E=0 WR32",CR                         ; 800 IF E=0 WR32
         .DB $2A,$03,"C=C+2",CR                               ; 810 C=C+2
         .DB $34,$03,"GO660",CR                               ; 820 GO660
         .DB $3E,$03,"PR",$22,$22,CR                          ; 830 PR""
         .DB $48,$03,"I=I+3",CR                               ; 840 I=I+3
         .DB $52,$03,"GO630",CR                               ; 850 GO630
         .DB $5C,$03,"END",CR                                 ; 860 END
DEMO_END:
