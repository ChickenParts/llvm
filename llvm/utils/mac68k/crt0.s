/*
 * Minimal classic 68K Macintosh entry point.
 *
 * The Segment Manager enters through the first CODE 0 jump-table entry.  It
 * has already established the application's A5 world.  The bootstrap runtime
 * aligns the stack to LLVM's current M68k ABI expectation, calls C main(), and
 * terminates with the _ExitToShell trap.  ExitToShell does not return, so the
 * launch-time stack frame does not need to be preserved while aligning SP.
 */

        .section .mac68k.start,"ax",@progbits
        .p2align 1
        .globl  _start
        .type   _start,@function
        .hidden main
_start:
        move.l  %sp,%d0
        and.l   #-8,%d0
        move.l  %d0,%sp
        bsr.w   main
        .word   0xA9F4                  /* _ExitToShell */
.Lunexpected_return:
        bra.b   .Lunexpected_return
        .size   _start,.-_start
