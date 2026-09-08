/*
 * Classic 68K Macintosh single-segment startup.
 *
 * CODE 1 contains a small serialization header before this ELF-linked image.
 * The startup locates the image with a PC-relative reference, applies every
 * internal R_68K_32 rebase recorded by llvm-mac68k-pack, clears BSS, runs C/C++
 * initialization arrays, calls main(), runs fini arrays, and returns to the
 * Finder with _ExitToShell. A4 remains the image base for the lifetime of the
 * process and A5 remains the Segment Manager application world.
 */

        /* A named negative displacement is accepted by the M68k assembler. */
        .set    MAC68K_RUNTIME_HEADER_OFFSET,-20

        .section .mac68k.start,"ax",@progbits
        .p2align 1
        .globl  _start
        .type   _start,@function
        .hidden main
        .hidden __cxa_finalize
_start:
        /* A4 is reserved by mac68k-clang and is callee-saved by the ABI. */
        lea     __mac68k_image_start(%pc),%a4
        lea     MAC68K_RUNTIME_HEADER_OFFSET(%a4),%a3

        /* Header fields: magic, version, image size, table offset, count. */
        move.l  16(%a3),%d0
        move.l  12(%a3),%d1
        move.l  %a3,%a0
        adda.l  %d1,%a0

.Lrebase_loop:
        cmpi.l  #0,%d0
        beq     .Lrebases_done
        moveq   #0,%d1
        move.w  (%a0)+,%d1
        move.l  %a3,%a1
        adda.l  %d1,%a1
        move.l  %a4,%d1
        add.l   %d1,(%a1)
        sub.l   #1,%d0
        bra     .Lrebase_loop

.Lrebases_done:
        /* The Resource Manager supplies zeroed memory, but clear BSS explicitly
         * so the contract remains valid if the container is copied by another
         * loader in the future. */
        lea     __mac68k_bss_start(%pc),%a0
        lea     __mac68k_bss_end(%pc),%a1
.Lclear_bss:
        move.l  %a0,%d0
        cmp.l   %a1,%d0
        beq     .Lbss_done
        move.b  #0,(%a0)+
        bra     .Lclear_bss

.Lbss_done:
        /* LLVM's M68k call lowering expects an eight-byte aligned call frame. */
        move.l  %sp,%d0
        and.l   #-8,%d0
        move.l  %d0,%sp

        lea     __mac68k_preinit_array_start(%pc),%a2
        lea     __mac68k_preinit_array_end(%pc),%a3
        bsr.w   .Lcall_array_forward

        lea     __mac68k_init_array_start(%pc),%a2
        lea     __mac68k_init_array_end(%pc),%a3
        bsr.w   .Lcall_array_forward

        bsr.w   main

        /* Clang's Itanium C++ ABI registers static destructors through
         * __cxa_atexit. Finalize all registrations before the remaining
         * linker-provided fini array. */
        moveq   #0,%d0
        move.l  %d0,-(%sp)
        bsr.w   __cxa_finalize
        lea     (4,%sp),%sp

        lea     __mac68k_fini_array_start(%pc),%a2
        lea     __mac68k_fini_array_end(%pc),%a3
        bsr.w   .Lcall_array_reverse

        .short  0xA9F4                  /* _ExitToShell */
.Lunexpected_return:
        bra     .Lunexpected_return

/* A2 is the cursor and A3 is the end. Both are callee-saved by C callees. */
.Lcall_array_forward:
        move.l  %a2,%d0
        cmp.l   %a3,%d0
        beq     .Lcall_array_forward_done
        move.l  (%a2)+,%a0
        move.l  %a0,%d0
        beq     .Lcall_array_forward
        jsr     (%a0)
        bra     .Lcall_array_forward
.Lcall_array_forward_done:
        rts

/* A2 is the beginning and A3 is the cursor/end. */
.Lcall_array_reverse:
        move.l  %a3,%d0
        cmp.l   %a2,%d0
        beq     .Lcall_array_reverse_done
        move.l  -(%a3),%a0
        move.l  %a0,%d0
        beq     .Lcall_array_reverse
        jsr     (%a0)
        bra     .Lcall_array_reverse
.Lcall_array_reverse_done:
        rts

        .size   _start,.-_start
