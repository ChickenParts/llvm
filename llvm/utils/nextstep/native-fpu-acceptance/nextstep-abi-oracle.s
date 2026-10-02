        .text
        .globl _native_fpu_abi_return_float
_native_fpu_abi_return_float:
        move.l  #0x3fc00000,%d0
        rts

        .globl _native_fpu_abi_return_double
_native_fpu_abi_return_double:
        move.l  #0x3ff80000,%d0
        moveq   #0,%d1
        rts

        .globl _native_fpu_abi_check_float_arg
_native_fpu_abi_check_float_arg:
        move.l  4(%sp),%d0
        cmpi.l  #0x3fc00000,%d0
        bne     .Lfloat_arg_bad
        moveq   #0,%d0
        rts
.Lfloat_arg_bad:
        moveq   #1,%d0
        rts

        .globl _native_fpu_abi_check_double_arg
_native_fpu_abi_check_double_arg:
        move.l  4(%sp),%d0
        cmpi.l  #0x3ff80000,%d0
        bne     .Ldouble_arg_bad
        move.l  8(%sp),%d0
        cmpi.l  #0,%d0
        bne     .Ldouble_arg_bad
        moveq   #0,%d0
        rts
.Ldouble_arg_bad:
        moveq   #1,%d0
        rts

        .globl _native_fpu_callee_saved_test
_native_fpu_callee_saved_test:
        suba.l  #144,%sp
        fmove.x %fp2,0(%sp)
        fmove.x %fp3,12(%sp)
        fmove.x %fp4,24(%sp)
        fmove.x %fp5,36(%sp)
        fmove.x %fp6,48(%sp)
        fmove.x %fp7,60(%sp)

        move.l  #.Lfp_ext_one,%a0
        fmove.x 0(%a0),%fp2
        move.l  #.Lfp_ext_two,%a0
        fmove.x 0(%a0),%fp3
        move.l  #.Lfp_ext_three,%a0
        fmove.x 0(%a0),%fp4
        move.l  #.Lfp_ext_four,%a0
        fmove.x 0(%a0),%fp5
        move.l  #.Lfp_ext_five,%a0
        fmove.x 0(%a0),%fp6
        move.l  #.Lfp_ext_six,%a0
        fmove.x 0(%a0),%fp7
        jsr     _native_fpu_clobber_fp2_to_fp7

        fmove.x %fp2,72(%sp)
        fmove.x %fp3,84(%sp)
        fmove.x %fp4,96(%sp)
        fmove.x %fp5,108(%sp)
        fmove.x %fp6,120(%sp)
        fmove.x %fp7,132(%sp)
        cmpi.l  #0x3fff0000,72(%sp)
        bne     .Lcallee_saved_bad
        cmpi.l  #0x80000000,76(%sp)
        bne     .Lcallee_saved_bad
        cmpi.l  #0x00000008,80(%sp)
        bne     .Lcallee_saved_bad
        cmpi.l  #0x3fff0000,84(%sp)
        bne     .Lcallee_saved_bad
        cmpi.l  #0x80000000,88(%sp)
        bne     .Lcallee_saved_bad
        cmpi.l  #0x00000010,92(%sp)
        bne     .Lcallee_saved_bad
        cmpi.l  #0x3fff0000,96(%sp)
        bne     .Lcallee_saved_bad
        cmpi.l  #0x80000000,100(%sp)
        bne     .Lcallee_saved_bad
        cmpi.l  #0x00000020,104(%sp)
        bne     .Lcallee_saved_bad
        cmpi.l  #0x3fff0000,108(%sp)
        bne     .Lcallee_saved_bad
        cmpi.l  #0x80000000,112(%sp)
        bne     .Lcallee_saved_bad
        cmpi.l  #0x00000040,116(%sp)
        bne     .Lcallee_saved_bad
        cmpi.l  #0x3fff0000,120(%sp)
        bne     .Lcallee_saved_bad
        cmpi.l  #0x80000000,124(%sp)
        bne     .Lcallee_saved_bad
        cmpi.l  #0x00000080,128(%sp)
        bne     .Lcallee_saved_bad
        cmpi.l  #0x3fff0000,132(%sp)
        bne     .Lcallee_saved_bad
        cmpi.l  #0x80000000,136(%sp)
        bne     .Lcallee_saved_bad
        cmpi.l  #0x00000100,140(%sp)
        bne     .Lcallee_saved_bad
        moveq   #0,%d0
        bra     .Lcallee_saved_done
.Lcallee_saved_bad:
        moveq   #1,%d0
.Lcallee_saved_done:
        fmove.x 0(%sp),%fp2
        fmove.x 12(%sp),%fp3
        fmove.x 24(%sp),%fp4
        fmove.x 36(%sp),%fp5
        fmove.x 48(%sp),%fp6
        fmove.x 60(%sp),%fp7
        adda.l  #144,%sp
        rts

        .section __TEXT,__const
        .align  2
.Lfp_ext_one:
        .long   0x3fff0000,0x80000000,0x00000008
.Lfp_ext_two:
        .long   0x3fff0000,0x80000000,0x00000010
.Lfp_ext_three:
        .long   0x3fff0000,0x80000000,0x00000020
.Lfp_ext_four:
        .long   0x3fff0000,0x80000000,0x00000040
.Lfp_ext_five:
        .long   0x3fff0000,0x80000000,0x00000080
.Lfp_ext_six:
        .long   0x3fff0000,0x80000000,0x00000100
