/*
 * Freestanding compiler and memory helpers for the classic Macintosh 68000
 * bootstrap. These routines use the LLVM M68k C ABI: scalar arguments are
 * stack-passed in four-byte slots, integer results use D0, and pointer results
 * use A0.
 */

        .text
        .p2align 1

        .globl  __mulsi3
        .type   __mulsi3,@function
__mulsi3:
        move.l  4(%sp),%d0
        move.l  8(%sp),%d1
        move.l  %d2,-(%sp)
        moveq   #0,%d2
.Lmulsi3_loop:
        btst    #0,%d1
        beq     .Lmulsi3_skip_add
        add.l   %d0,%d2
.Lmulsi3_skip_add:
        add.l   %d0,%d0
        lsr.l   #1,%d1
        bne     .Lmulsi3_loop
        move.l  %d2,%d0
        move.l  (%sp)+,%d2
        rts
        .size   __mulsi3,.-__mulsi3

/* Input D0=numerator, D1=denominator. Output D0=quotient, D1=remainder. */
        .type   __mac68k_udivmodsi4,@function
__mac68k_udivmodsi4:
        movem.l %d2-%d4,-(%sp)
        move.l  %d1,%d3
        moveq   #0,%d1
        moveq   #0,%d2
        cmpi.l  #0,%d3
        beq     .Ludiv_zero
        moveq   #32,%d4
.Ludiv_loop:
        add.l   %d0,%d0
        addx.l  %d1,%d1
        add.l   %d2,%d2
        cmp.l   %d3,%d1
        bcs     .Ludiv_no_subtract
        sub.l   %d3,%d1
        add.l   #1,%d2
.Ludiv_no_subtract:
        sub.l   #1,%d4
        bne     .Ludiv_loop
        move.l  %d2,%d0
        movem.l (%sp)+,%d2-%d4
        rts
.Ludiv_zero:
        move.l  %d0,%d1
        moveq   #-1,%d0
        movem.l (%sp)+,%d2-%d4
        rts
        .size   __mac68k_udivmodsi4,.-__mac68k_udivmodsi4

        .globl  __udivsi3
        .type   __udivsi3,@function
__udivsi3:
        move.l  4(%sp),%d0
        move.l  8(%sp),%d1
        bsr.w   __mac68k_udivmodsi4
        rts
        .size   __udivsi3,.-__udivsi3

        .globl  __umodsi3
        .type   __umodsi3,@function
__umodsi3:
        move.l  4(%sp),%d0
        move.l  8(%sp),%d1
        bsr.w   __mac68k_udivmodsi4
        move.l  %d1,%d0
        rts
        .size   __umodsi3,.-__umodsi3

        .globl  __divsi3
        .type   __divsi3,@function
__divsi3:
        move.l  4(%sp),%d0
        move.l  8(%sp),%d1
        move.l  %d2,-(%sp)
        moveq   #0,%d2
        cmpi.l  #0,%d0
        bpl     .Ldiv_numerator_ready
        neg.l   %d0
        eori.l  #1,%d2
.Ldiv_numerator_ready:
        cmpi.l  #0,%d1
        bpl     .Ldiv_denominator_ready
        neg.l   %d1
        eori.l  #1,%d2
.Ldiv_denominator_ready:
        bsr.w   __mac68k_udivmodsi4
        cmpi.l  #0,%d2
        beq     .Ldiv_result_ready
        neg.l   %d0
.Ldiv_result_ready:
        move.l  (%sp)+,%d2
        rts
        .size   __divsi3,.-__divsi3

        .globl  __modsi3
        .type   __modsi3,@function
__modsi3:
        move.l  4(%sp),%d0
        move.l  8(%sp),%d1
        move.l  %d2,-(%sp)
        moveq   #0,%d2
        cmpi.l  #0,%d0
        bpl     .Lmod_numerator_ready
        neg.l   %d0
        moveq   #1,%d2
.Lmod_numerator_ready:
        cmpi.l  #0,%d1
        bpl     .Lmod_denominator_ready
        neg.l   %d1
.Lmod_denominator_ready:
        bsr.w   __mac68k_udivmodsi4
        move.l  %d1,%d0
        cmpi.l  #0,%d2
        beq     .Lmod_result_ready
        neg.l   %d0
.Lmod_result_ready:
        move.l  (%sp)+,%d2
        rts
        .size   __modsi3,.-__modsi3

        .globl  memcpy
        .type   memcpy,@function
memcpy:
        move.l  4(%sp),%a0
        move.l  8(%sp),%a1
        move.l  12(%sp),%d0
        move.l  %a0,%d1
        cmpi.l  #0,%d0
        beq     .Lmemcpy_done
.Lmemcpy_loop:
        move.b  (%a1)+,(%a0)+
        sub.l   #1,%d0
        bne     .Lmemcpy_loop
.Lmemcpy_done:
        move.l  %d1,%a0
        rts
        .size   memcpy,.-memcpy

        .globl  memmove
        .type   memmove,@function
memmove:
        move.l  4(%sp),%a0
        move.l  8(%sp),%a1
        move.l  12(%sp),%d0
        move.l  %a0,%d1
        cmpi.l  #0,%d0
        beq     .Lmemmove_done
        /* D1 retains the destination pointer; CMPA is not assembled by LLVM. */
        cmp.l   %a1,%d1
        bls     .Lmemmove_forward
        adda.l  %d0,%a0
        adda.l  %d0,%a1
.Lmemmove_backward_loop:
        move.b  -(%a1),-(%a0)
        sub.l   #1,%d0
        bne     .Lmemmove_backward_loop
        bra     .Lmemmove_done
.Lmemmove_forward:
        move.b  (%a1)+,(%a0)+
        sub.l   #1,%d0
        bne     .Lmemmove_forward
.Lmemmove_done:
        move.l  %d1,%a0
        rts
        .size   memmove,.-memmove

        .globl  memset
        .type   memset,@function
memset:
        move.l  4(%sp),%a0
        move.l  8(%sp),%d0
        move.l  12(%sp),%d1
        move.l  %a0,%a1
        cmpi.l  #0,%d1
        beq     .Lmemset_done
.Lmemset_loop:
        move.b  %d0,(%a0)+
        sub.l   #1,%d1
        bne     .Lmemset_loop
.Lmemset_done:
        move.l  %a1,%a0
        rts
        .size   memset,.-memset

        .globl  memcmp
        .type   memcmp,@function
memcmp:
        move.l  4(%sp),%a0
        move.l  8(%sp),%a1
        move.l  12(%sp),%d0
        move.l  %d2,-(%sp)
        cmpi.l  #0,%d0
        beq     .Lmemcmp_equal
.Lmemcmp_loop:
        moveq   #0,%d1
        moveq   #0,%d2
        move.b  (%a0)+,%d1
        move.b  (%a1)+,%d2
        cmp.l   %d2,%d1
        bne     .Lmemcmp_difference
        sub.l   #1,%d0
        bne     .Lmemcmp_loop
.Lmemcmp_equal:
        moveq   #0,%d0
        move.l  (%sp)+,%d2
        rts
.Lmemcmp_difference:
        sub.l   %d2,%d1
        move.l  %d1,%d0
        move.l  (%sp)+,%d2
        rts
        .size   memcmp,.-memcmp

        .globl  strlen
        .type   strlen,@function
strlen:
        move.l  4(%sp),%a0
        moveq   #0,%d0
.Lstrlen_loop:
        move.b  (%a0)+,%d1
        beq     .Lstrlen_done
        add.l   #1,%d0
        bra     .Lstrlen_loop
.Lstrlen_done:
        rts
        .size   strlen,.-strlen
