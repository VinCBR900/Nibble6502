; File    : test.asm
; Version : 1.0
; Purpose : Power-on self test ROM (2716, $F800-$FFFF) for the nibble6502
;           board: RAM pattern test, stack/BRK test, code run from RAM.
; Usage   : 64tass -b -o test.bin test.asm      (2048-byte image)
;           On halt, read the result on 2716 pins 19/22/23 (A10/A9/A8):
;             A10 A9 A8
;              1   0  1   PASS                     ($FD00)
;              0   1  0   RAM pattern test failed  ($FA00)
;              0   1  1   stack / BRK failed       ($FB00)
;              1   1  0   run-from-RAM failed      ($FE00)
; History : 1.0  2026-12-29  First release.

        .cpu "6502"

RAMRUN  = $40           ; where the RAM-resident routine is copied
CELL    = $60           ; scratch byte used by the RAM routine
WANT    = $62           ; expected value
PAGEX   = $1d           ; page 1 pattern differs from page 0 by this

* = $f800

; reset  : run all tests
; In     : nothing.   Out: halts in one of the loops listed above.
; Clobbers: A, X, Y, S, all RAM.
reset   sei
        cld

; march  : fill then verify $0000-$01FF with four seeds, registers only
; In     : nothing.   Out: falls through, or jumps to fail_ram.
; Clobbers: A, X, Y, $0000-$01FF.
march   ldy #3
m_seed  ldx #0
m_fill  txa
        eor seeds,y
        sta $00,x
        eor #PAGEX
        sta $0100,x
        inx
        bne m_fill
m_chk   txa
        eor seeds,y
        cmp $00,x
        bne to_ram
        eor #PAGEX
        cmp $0100,x
        bne to_ram
        inx
        bne m_chk
        dey
        bpl m_seed
        bmi stack
to_ram  jmp fail_ram

; stack  : push/pull, nested JSR, BRK/RTI (three writes in a row)
; In     : RAM good.  Out: falls through, or jumps to fail_stk.
; Clobbers: A, X, S, stack page.
stack   ldx #$ff
        txs
        lda #$5a
        pha
        lda #$a5
        pha
        pla
        cmp #$a5
        bne to_stk
        pla
        cmp #$5a
        bne to_stk
        jsr sub1
        cpx #$c3
        bne to_stk
        ldx #0
        brk
        .byte $ea               ; BRK skips this byte
        cpx #$b5
        bne to_stk
        tsx
        cpx #$ff
        beq ramexec
to_stk  jmp fail_stk

; ramexec: copy a routine to RAM and call it with 256 values
; In     : RAM good.  Out: jumps to pass or fail_exec.
; Clobbers: A, X, Y, $40-$62, stack page.
ramexec ldy #size(ramsrc)-1
r_copy  lda ramsrc,y
        sta RAMRUN,y
        dey
        bpl r_copy
        ldx #0
r_loop  txa
        jsr RAMRUN              ; returns Y = X+1
        dey
        stx WANT
        cpy WANT
        bne to_exe
        inx
        bne r_loop
        jmp pass
to_exe  jmp fail_exec

; ramsrc : position independent, runs at RAMRUN
; In     : A = value. Out: Y = value+1.
; Clobbers: Y, flags, CELL.
ramsrc  .block
        sta CELL                ; write, then opcode fetch from RAM
        inc CELL                ; read-modify-write
        ldy CELL
        rts
        .endblock

; sub1   : nested subroutine check
; In     : nothing.   Out: X = $C3.   Clobbers: X, flags.
sub1    jsr sub2
        inx
        rts

; sub2   : In: nothing.  Out: X = $C2.  Clobbers: X, flags.
sub2    ldx #$c2
        rts

; irq    : BRK handler.  In: nothing.  Out: X = $B5.  Clobbers: X.
irq     ldx #$b5
; nmi    : In: nothing.  Out: nothing.  Clobbers: nothing.
nmi     rti

seeds   .byte $00, $ff, $55, $aa

; Result loops: A10..A8 identify the result (see header).
; In: nothing.  Out: never returns.  Clobbers: nothing.
* = $fa00
fail_ram  jmp fail_ram
* = $fb00
fail_stk  jmp fail_stk
* = $fd00
pass      jmp pass
* = $fe00
fail_exec jmp fail_exec

* = $fffa
        .word nmi, reset, irq
