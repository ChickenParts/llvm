#define SYM2(p, n) p##n
#define SYM1(p, n) SYM2(p, n)
#define SYM(n) SYM1(__USER_LABEL_PREFIX__, n)
.text
.globl SYM(check_mulsi3_abi)
SYM(check_mulsi3_abi):
        movem.l %d2-%d7/%a2-%a6, -(%sp)
        move.l  %sp, %a2
        move.l  #0x11111112, %d2
        move.l  #0x11111113, %d3
        move.l  #0x11111114, %d4
        move.l  #0x11111115, %d5
        move.l  #0x11111116, %d6
        move.l  #0x11111117, %d7
        move.l  #0x22222223, %a3
        move.l  #0x22222224, %a4
        move.l  #0x22222225, %a5
        move.l  #0x22222226, %a6
        move.l  #3, -(%sp)
        move.l  #0x12345678, -(%sp)
        jsr     SYM(__mulsi3)
        addq.l  #8, %sp
        cmpi.l  #0x369d0368, %d0
        bne     .Lfail
        cmpa.l  %sp, %a2
        bne     .Lfail
        cmpi.l  #0x11111112, %d2
        bne     .Lfail
        cmpi.l  #0x11111113, %d3
        bne     .Lfail
        cmpi.l  #0x11111114, %d4
        bne     .Lfail
        cmpi.l  #0x11111115, %d5
        bne     .Lfail
        cmpi.l  #0x11111116, %d6
        bne     .Lfail
        cmpi.l  #0x11111117, %d7
        bne     .Lfail
        move.l  %a3, %d1
        cmpi.l  #0x22222223, %d1
        bne     .Lfail
        move.l  %a4, %d1
        cmpi.l  #0x22222224, %d1
        bne     .Lfail
        move.l  %a5, %d1
        cmpi.l  #0x22222225, %d1
        bne     .Lfail
        move.l  %a6, %d1
        cmpi.l  #0x22222226, %d1
        bne     .Lfail
        moveq   #0, %d0
        bra     .Ldone
.Lfail:
        moveq   #1, %d0
.Ldone:
        movem.l (%sp)+, %d2-%d7/%a2-%a6
        rts
#ifdef __ELF__
.section .note.GNU-stack,"",%progbits
#endif
