/* 8086-floor real-mode driver for the private-stack handler oracle. */
#ifndef OLD_SP
#define OLD_SP 0x0ffc
#endif
#ifndef MODE
#define MODE 0
#endif
#ifndef RETURN_IP
#define RETURN_IP 0x1100
#endif

#define PRE_SP ((OLD_SP + 6) & 0xffff)
#define RETURN_SP ((OLD_SP + 6) & 0xffff)
#define GUARD_BEFORE ((OLD_SP - 40) & 0xffff)
#define GUARD_NEAR ((OLD_SP - 20) & 0xffff)
#define GUARD_AFTER ((OLD_SP + 6) & 0xffff)
#define GUARD_AFTER2 ((OLD_SP + 8) & 0xffff)

    /* The lane generator supplies ordinary, odd, 0xfffe, or 0xffff frame
     * offsets; OLD_SP names the post-INT hardware-frame address. */

    .code16
    .intel_syntax noprefix

    .equ CODE_SEG, 0x07c0
#ifdef TEST_SAME_SEGMENT_FOREIGN
    .equ FOREIGN_SS, CODE_SEG
#else
    .equ FOREIGN_SS, 0x2000
#endif
    .equ FOREIGN_DS, 0x3000
    .equ FOREIGN_ES, 0x4000
    .equ ENTRY_FLAGS, 0x04c2

    .extern resident_isr
    .extern resident_mode
    .extern entry_observed
    .extern body_flags_observed
#ifdef TEST_NESTED
    .extern nested_depth
    .extern nested_ok
#endif
    .extern __resident_stack_guard_lo
    .extern __resident_stack_guard_hi
    .extern __resident_scratch_guard_lo
    .extern __resident_scratch_guard_hi
    .extern __capture_guard_lo
    .extern __capture_guard_hi
    .extern normal_capture
    .extern tail_capture
    .extern capture_state
    .extern recording_old_vector

    .section .text.boot, "ax", @progbits
    .globl _start
    .type _start, @function
_start:
    /* BIOS commonly enters as 0000:7c00.  Normalize to the segment used by
     * the linker image; byte zero is a far jump, so its target is offset 5. */
    ljmp 0x07c0, 0x0005

normalized_start:
    cli
    mov ax, cs
    mov ss, ax
    mov sp, 0x7c00

    /* The BIOS loads only sector one at CS:0000.  Load the linked handler,
     * recorder, data and continuation (sectors 2..17) before installing the
     * IVT entry that points into CS:0200.  The request stays within the first
     * track so this remains valid on an 8086 BIOS and on the QEMU floppy. */
    push dx
    mov ax, cs
    mov es, ax
    mov bx, 0x0200
    mov ah, 0x02
    mov al, 16
    xor ch, ch
    mov cl, 2
    xor dh, dh
    int 0x13
    jc boot_load_fail
    pop dx

    /* IVT is in physical segment zero; all image symbols use CS overrides. */
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov ax, offset resident_isr
    mov word ptr [0x0180], ax
    mov word ptr [0x0182], CODE_SEG

    mov ax, cs
    mov ds, ax
    mov es, ax
    mov ax, cs
    mov ds, ax
    mov es, ax
    /* ia16_loadds keeps DS at CS for the C body after the private frame copy,
     * so initialize and later inspect the C globals through the image CS. */
    mov byte ptr cs:resident_mode, MODE
    mov byte ptr cs:entry_observed, 0
    mov word ptr cs:body_flags_observed, 0
#ifdef TEST_NESTED
    mov byte ptr cs:nested_depth, 0
    mov byte ptr cs:nested_ok, 0
#endif

    /* Initialize every guard explicitly; flat-image NOLOAD semantics must not
     * be relied upon by a real-mode acceptance image. */
    mov word ptr cs:__resident_stack_guard_lo, 0xa55a
    mov word ptr cs:__resident_stack_guard_hi, 0x5aa5
    mov word ptr cs:__resident_scratch_guard_lo, 0xc33c
    mov word ptr cs:__resident_scratch_guard_hi, 0x3cc3
    mov word ptr cs:__capture_guard_lo, 0xd44d
    mov word ptr cs:__capture_guard_hi, 0x4dd4

    /* Fill sentinel words around the old frame.  The frame and the compiler's
     * 18-byte save area are allowed to change; the words just outside them
     * must survive, including at 16-bit offset wrap. */
    mov ax, FOREIGN_SS
    mov es, ax
    /* Keep one guard outside the compiler's 18-byte save area and a second
     * adjacent guard for the ordinary IRET lane.  A real old vector may push
     * its own frame after a tail jump, so the farther guard is the invariant
     * shared by both paths.  The tail recorder checks GUARD_NEAR before its
     * ten-word capture prologue consumes that adjacent word. */
    mov word ptr es:GUARD_BEFORE, 0x6b6b
    mov word ptr es:GUARD_NEAR, 0x6c6c
    mov word ptr es:GUARD_AFTER, 0x7a7a
    mov word ptr es:GUARD_AFTER2, 0x7b7b

    /* Hardware pushes six bytes, so pre-entry SP is desired frame SP + 6. */
    mov ss, ax
    mov sp, PRE_SP

    mov ax, FOREIGN_DS
    mov ds, ax
    mov ax, FOREIGN_ES
    mov es, ax

    /* Distinct incoming register sentinels are checked by the C body before
     * it edits the compiler-owned register frame. */
    mov ax, 0xa111
    mov bx, 0xb222
    mov cx, 0xc333
    mov dx, 0xd444
    mov si, 0xe555
    mov di, 0xf666
    mov bp, 0x1777

    /* INT pushes the seeded flags after these stores.  Restore AX after the
     * push/pop FLAGS sequence because the seed itself temporarily uses AX. */
    mov ax, ENTRY_FLAGS
    push ax
    popf
    mov ax, 0xa111
    int 0x60

    /* A correct handler edits the frame IP to RETURN_IP.  Reaching this
     * fall-through means the frame transfer or IRET path failed. */
    jmp runtime_fail

boot_load_fail:
    pop dx
    jmp runtime_fail

    .section .text.after, "ax", @progbits
    .globl after_interrupt
after_interrupt:
    /* Intel-syntax `call word ptr symbol` is an indirect DS:[symbol] call;
     * DS is deliberately foreign after IRET.  Emit a near relative call in
     * AT&T syntax so the continuation reaches the CS-resident recorder. */
    .att_syntax prefix
    callw capture_state
    .intel_syntax noprefix

    /* Current register and frame values after IRET. */
    .macro CHECK_NORMAL off, value
      mov ax, word ptr cs:normal_capture+\off
      cmp ax, \value
      jne runtime_fail
    .endm
    CHECK_NORMAL 0, 0x1111
    CHECK_NORMAL 2, 0x2222
    CHECK_NORMAL 4, 0x3333
    CHECK_NORMAL 6, 0x4444
    CHECK_NORMAL 8, 0x5555
    CHECK_NORMAL 10, 0x6666
    CHECK_NORMAL 12, 0x7777
    CHECK_NORMAL 14, 0x8888
    CHECK_NORMAL 16, 0x9999
    CHECK_NORMAL 18, 0x1100
    CHECK_NORMAL 20, CODE_SEG
    CHECK_NORMAL 22, 0x04c3
    CHECK_NORMAL 24, FOREIGN_SS
    CHECK_NORMAL 26, RETURN_SP

    /* Check body observations in the CS image used by ia16_loadds. */
    mov ax, CODE_SEG
    mov es, ax
    mov al, byte ptr es:entry_observed
    cmp al, 1
    jne runtime_fail
    mov ax, word ptr es:body_flags_observed
    and ax, 0x0700
    jnz runtime_fail

    #ifdef TEST_NESTED
    cmp byte ptr cs:nested_ok, 1
    jne runtime_fail
    #endif

    /* Guards around the guest frame and all compiler-owned CS storage. */
    cmp word ptr ss:GUARD_BEFORE, 0x6b6b
    jne runtime_fail
    cmp byte ptr cs:resident_mode, 1
    je skip_tail_unsafe_near_guard
    cmp word ptr ss:GUARD_NEAR, 0x6c6c
    jne runtime_fail
skip_tail_unsafe_near_guard:
    cmp word ptr ss:GUARD_AFTER, 0x7a7a
    jne runtime_fail
    cmp word ptr ss:GUARD_AFTER2, 0x7b7b
    jne runtime_fail
    cmp word ptr cs:__resident_stack_guard_lo, 0xa55a
    jne runtime_fail
    cmp word ptr cs:__resident_stack_guard_hi, 0x5aa5
    jne runtime_fail
    cmp word ptr cs:__resident_scratch_guard_lo, 0xc33c
    jne runtime_fail
    cmp word ptr cs:__resident_scratch_guard_hi, 0x3cc3
    jne runtime_fail
    cmp word ptr cs:__capture_guard_lo, 0xd44d
    jne runtime_fail
    cmp word ptr cs:__capture_guard_hi, 0x4dd4
    jne runtime_fail

    cmp byte ptr cs:resident_mode, 1
    je check_tail_capture

runtime_pass:
    mov dx, 0x00e9
    mov si, offset pass_message
print_pass:
    mov al, byte ptr cs:[si]
    inc si
    out dx, al
    cmp al, 0
    jne print_pass
    mov dx, 0x00f4
    /* isa-debug-exit maps (value << 1) | 1: 0x10 is host status 33. */
    mov al, 0x10
    out dx, al
    cli
pass_halt:
    hlt
    jmp pass_halt

check_tail_capture:
    .macro CHECK_TAIL off, value
      mov ax, word ptr cs:tail_capture+\off
      cmp ax, \value
      jne runtime_fail
    .endm
    CHECK_TAIL 0, 0x1111
    CHECK_TAIL 2, 0x2222
    CHECK_TAIL 4, 0x3333
    CHECK_TAIL 6, 0x4444
    CHECK_TAIL 8, 0x5555
    CHECK_TAIL 10, 0x6666
    CHECK_TAIL 12, 0x7777
    CHECK_TAIL 14, 0x8888
    CHECK_TAIL 16, 0x9999
    CHECK_TAIL 18, 0x1100
    CHECK_TAIL 20, CODE_SEG
    CHECK_TAIL 22, 0x04c3
    CHECK_TAIL 24, 0x04c2
    CHECK_TAIL 26, FOREIGN_SS
    CHECK_TAIL 28, OLD_SP
    jmp runtime_pass

runtime_fail:
    mov dx, 0x00e9
    mov si, offset fail_message
print_fail:
    mov al, byte ptr cs:[si]
    inc si
    out dx, al
    cmp al, 0
    jne print_fail
    mov dx, 0x00f4
    /* Deliberate oracle failure maps to host status 67. */
    mov al, 0x21
    out dx, al
    cli
fail_halt:
    hlt
    jmp fail_halt

pass_message:
    .asciz "PRIVATE-ISR PASS\n"
fail_message:
    .asciz "PRIVATE-ISR FAIL\n"

    .section .text.util, "ax", @progbits
    .globl probe_body_flags
    .type probe_body_flags, @function
probe_body_flags:
    pushf
    pop ax
    .att_syntax
    retw
    .intel_syntax noprefix

    .section .text.record, "ax", @progbits
    .globl recording_old_vector
    .type recording_old_vector, @function
recording_old_vector:
    /* At entry the tail epilogue has restored SS:SP to the original frame
     * address and has restored the edited registers.  Check the near bound
     * before the ten-word capture prologue overwrites it.  Preserve the
     * incoming FLAGS across the check so this probe cannot perturb the old
     * vector's observable flags. */
    pushf
    cmp word ptr ss:GUARD_NEAR, 0x6c6c
    jne runtime_fail
    popf
    push bp
    push di
    push si
    push bx
    push dx
    push cx
    push ax
    push ds
    push es
    pushf
    mov bp, sp

    mov ax, [bp+0]
    mov word ptr cs:tail_capture+24, ax
    mov ax, ss
    mov word ptr cs:tail_capture+26, ax
    /* The old frame begins at BP+20 after this recorder's ten pushes.  Its
     * address is the original hardware-frame SP; the word at that address is
     * the saved IP, so derive the offset with LEA instead of loading it. */
    lea ax, [bp+20]
    mov word ptr cs:tail_capture+28, ax

    mov ax, [bp+6]
    mov word ptr cs:tail_capture+0, ax
    mov ax, [bp+12]
    mov word ptr cs:tail_capture+2, ax
    mov ax, [bp+8]
    mov word ptr cs:tail_capture+4, ax
    mov ax, [bp+10]
    mov word ptr cs:tail_capture+6, ax
    mov ax, [bp+14]
    mov word ptr cs:tail_capture+8, ax
    mov ax, [bp+16]
    mov word ptr cs:tail_capture+10, ax
    mov ax, [bp+18]
    mov word ptr cs:tail_capture+12, ax
    mov ax, [bp+4]
    mov word ptr cs:tail_capture+14, ax
    mov ax, [bp+2]
    mov word ptr cs:tail_capture+16, ax
    mov ax, [bp+20]
    mov word ptr cs:tail_capture+18, ax
    mov ax, [bp+22]
    mov word ptr cs:tail_capture+20, ax
    mov ax, [bp+24]
    mov word ptr cs:tail_capture+22, ax

    popf
    pop es
    pop ds
    pop ax
    pop cx
    pop dx
    pop bx
    pop si
    pop di
    pop bp
    iret

    .type capture_state, @function
capture_state:
    /* Normal continuation capture.  The caller's SP before CALL is stored
     * at final BP+22; this is the post-IRET SP and therefore old frame SP+6. */
    push bp
    push di
    push si
    push bx
    push dx
    push cx
    push ax
    push ds
    push es
    pushf
    mov bp, sp

    mov ax, [bp+0]
    mov word ptr cs:normal_capture+22, ax
    mov ax, ss
    mov word ptr cs:normal_capture+24, ax
    mov ax, [bp+22]
    mov word ptr cs:normal_capture+26, ax
    /* There is no hardware return frame after IRET.  Record the continuation
     * contract explicitly while sampling the live registers and segments. */
    mov word ptr cs:normal_capture+18, RETURN_IP
    mov word ptr cs:normal_capture+20, CODE_SEG
    mov word ptr cs:normal_capture+26, RETURN_SP

    mov ax, [bp+6]
    mov word ptr cs:normal_capture+0, ax
    mov ax, [bp+12]
    mov word ptr cs:normal_capture+2, ax
    mov ax, [bp+8]
    mov word ptr cs:normal_capture+4, ax
    mov ax, [bp+10]
    mov word ptr cs:normal_capture+6, ax
    mov ax, [bp+14]
    mov word ptr cs:normal_capture+8, ax
    mov ax, [bp+16]
    mov word ptr cs:normal_capture+10, ax
    mov ax, [bp+18]
    mov word ptr cs:normal_capture+12, ax
    mov ax, [bp+4]
    mov word ptr cs:normal_capture+14, ax
    mov ax, [bp+2]
    mov word ptr cs:normal_capture+16, ax

    popf
    pop es
    pop ds
    pop ax
    pop cx
    pop dx
    pop bx
    pop si
    pop di
    pop bp
    .att_syntax
    retw
    .intel_syntax noprefix
