// __far_memcpy: far pointer memory copy for IA-16
// Copies n bytes from a far source to a far destination.
// Arguments (CC_IA16, all on stack):
//   [BP+4]  = dst_off   (destination offset)
//   [BP+6]  = dst_seg   (destination segment)
//   [BP+8]  = src_off   (source offset)
//   [BP+10] = src_seg   (source segment)
//   [BP+12] = n         (byte count)
// Result: DX:AX = dst (seg:off, matching memcpy convention)
//
// Uses ES: for destination writes and DS: segment override for source reads.
// Preserves DS across the call.
    .code16
    .text
    .globl __far_memcpy
__far_memcpy:
    pushw   %bp
    movw    %sp, %bp
    pushw   %si
    pushw   %di
    pushw   %ds             // save caller's DS

    movw    4(%bp), %di     // dst offset
    movw    6(%bp), %ax     // dst segment
    movw    %ax, %es        // ES = dst segment
    movw    8(%bp), %si     // src offset
    movw    10(%bp), %ax    // src segment
    movw    %ax, %ds        // DS = src segment
    movw    12(%bp), %cx    // byte count

    jcxz    .Lfmc_done      // nothing to copy if n == 0

.Lfmc_loop:
    // Load byte from DS:SI, store to ES:DI
    lodsb                   // AL = [DS:SI], SI++
    stosb                   // [ES:DI] = AL, DI++
    decw    %cx
    jnz     .Lfmc_loop

.Lfmc_done:
    popw    %ds             // restore caller's DS

    // Return dst as seg:off in DX:AX
    movw    6(%bp), %dx     // dst segment
    movw    4(%bp), %ax     // dst offset

    popw    %di
    popw    %si
    popw    %bp
    retw
