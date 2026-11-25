bits 16
cpu 8086
org 0x100

%ifndef CHILD_DATA_SEG
%define CHILD_DATA_SEG 0
%endif
%ifndef CHILD_LOAD_DELTA
%define CHILD_LOAD_DELTA 0x10
%endif
%ifndef CHILD_BSS_OFFSET
%define CHILD_BSS_OFFSET 0
%endif
%ifndef CHILD_STACK_FLOOR
%define CHILD_STACK_FLOOR 0xe000
%endif
%ifndef ENV_PARAGRAPHS
%define ENV_PARAGRAPHS 0x120
%endif

start:
        cli
        mov     ax, cs
        mov     ss, ax
        mov     sp, 0x0f00
        sti
        mov     ds, ax
        mov     es, ax

        ; Leave a known parent block, then put the environment immediately
        ; before the child allocation so the child's PSP segment is known.
        mov     bx, 0x0100
        mov     ah, 0x4a
        int     0x21
        jc      setup_failed
        mov     bx, ENV_PARAGRAPHS
        mov     ah, 0x48
        int     0x21
        jc      setup_failed
        mov     [environment_segment], ax
        mov     [exec_parameters], ax
        call    build_environment

        mov     word [child_psp_segment], 0

%ifdef PATH_BOUNDARY_ONLY
        mov     dx, 0x00e9
        mov     al, 'P'
        out     dx, al
        ; Each shim reports its PSP and seeds its own BSS/stack sentinels.
        ; The exact-fit child must pass at this linked floor.
        mov     si, startup_name
        mov     di, maximum_tail
        call    execute_child
        call    print_child_status
        cmp     ax, 0x0032
        jne     child_failed
        mov     ax, [0x80]
        mov     [child_psp_segment], ax
        xor     al, al
        call    verify_sentinels
        jc      sentinel_failed
        call    verify_path_guard
        jc      path_guard_failed

        ; One additional stored path byte must refuse before BSS or stack use.
        call    prepare_over_child
        mov     si, startup_name
        mov     di, maximum_tail
        call    execute_child
        call    print_child_status
        cmp     ax, 0x00ff
        jne     child_failed
        mov     ax, [0x80]
        mov     [child_psp_segment], ax
        mov     al, 0xa5
        call    verify_sentinels
        jc      sentinel_failed
        call    verify_path_guard
        jc      path_guard_failed
%else
        ; Ordinary quoted/backslash parsing with the maximal environment.
        mov     si, startup_name
        mov     di, ordinary_tail
        call    execute_child
        call    print_child_status
        cmp     ax, 0x0031
        jne     child_failed
        ; The child reports its real PSP segment into our unused PSP tail
        ; word, so sentinels target the DOS-selected load address rather than
        ; assuming an allocator layout.
        mov     ax, [0x80]
        mov     [child_psp_segment], ax

        ; A leading empty entry is malformed, not an empty environment. The
        ; child must refuse before it clears BSS or reaches the stack floor.
        call    build_malformed_environment
        mov     si, startup_name
        mov     di, ordinary_tail
        call    seed_sentinels
        call    execute_child
        call    print_child_status
        cmp     ax, 0x00ff
        jne     child_failed
        mov     al, 0xa5
        call    verify_sentinels
        jc      sentinel_failed
        call    build_environment

        ; Maximum environment and command-tail sizes with the real 88-byte
        ; executable path appended by DOS after eight nested 8.3 directories.
        mov     si, startup_name
        mov     di, maximum_tail
        call    seed_sentinels
        call    execute_child
        call    print_child_status
        cmp     ax, 0x0032
        jne     child_failed
        xor     al, al
        call    verify_sentinels
        jc      sentinel_failed

        ; The same linker floor with a one-byte-larger configured reserve
        ; must refuse before BSS clear or stack-floor writes.
        call    prepare_over_child
        mov     si, startup_name
        mov     di, maximum_tail
        call    seed_sentinels
        call    execute_child
        call    print_child_status
        cmp     ax, 0x00ff
        jne     child_failed
        mov     al, 0xa5
        call    verify_sentinels
        jc      sentinel_failed
%endif

        mov     si, pass_message
        mov     al, 0x10
        jmp     debug_exit

execute_child:
        mov     [exec_parameters + 2], di
        mov     ax, cs
        mov     [exec_parameters + 4], ax
        mov     word [exec_parameters + 6], 0x005c
        mov     [exec_parameters + 8], ax
        mov     word [exec_parameters + 10], 0x006c
        mov     [exec_parameters + 12], ax
        mov     dx, si
        mov     bx, exec_parameters
        mov     ax, cs
        mov     es, ax
        mov     ax, 0x4b00
        int     0x21
        jc      setup_failed
        mov     ah, 0x4d
        int     0x21
        mov     dx, cs
        mov     ds, dx
        ret

print_child_status:
        push    ax
        mov     dx, 0x00e9
        mov     al, 'S'
        out     dx, al
        pop     ax
        push    ax
        mov     dx, 0x00e9
        out     dx, al
        mov     al, ah
        out     dx, al
        pop     ax
        ret

seed_sentinels:
        push    ax
        push    es
        mov     ax, [child_psp_segment]
        add     ax, CHILD_LOAD_DELTA
        add     ax, CHILD_DATA_SEG
        mov     es, ax
        mov     byte [es:CHILD_BSS_OFFSET], 0xa5
        mov     word [es:CHILD_STACK_FLOOR], 0x5aa5
        pop     es
        pop     ax
        ret

verify_sentinels:
        push    ax
        push    es
        mov     [expected_bss], al
        mov     ax, [child_psp_segment]
        add     ax, CHILD_LOAD_DELTA
        add     ax, CHILD_DATA_SEG
        mov     es, ax
        mov     al, [expected_bss]
        cmp     byte [es:CHILD_BSS_OFFSET], al
        jne     .bss_failed
        cmp     word [es:CHILD_STACK_FLOOR], 0x5aa5
        jne     .stack_failed
        clc
        jmp     .done
.bss_failed:
        mov     byte [sentinel_fault], 'B'
        mov     dx, 0x00e9
        mov     al, 'B'
        out     dx, al
        mov     al, [es:CHILD_BSS_OFFSET]
        out     dx, al
        stc
        jmp     .done
.stack_failed:
        mov     byte [sentinel_fault], 'S'
        stc
.done:
        pop     es
        pop     ax
        ret

verify_path_guard:
        push    ax
        push    es
        mov     ax, [0x82]
        test    ax, ax
        jz      .failed
        mov     es, ax
        cmp     byte [es:4359], 0xa5
        jne     .failed
        cmp     word [es:4360], 0x5aa5
        jne     .failed
        clc
        jmp     .done
.failed:
        mov     dx, 0x00e9
        mov     al, 'G'
        out     dx, al
        stc
.done:
        pop     es
        pop     ax
        ret

build_environment:
        push    ax
        push    bx
        push    cx
        push    di
        push    es
        mov     ax, [environment_segment]
        mov     es, ax
        xor     di, di
%ifdef MIN_ENV
        mov     word [es:di], 0
%else
        mov     cx, 127
.short_entries:
        mov     byte [es:di], 'A'
        inc     di
        mov     byte [es:di], '='
        inc     di
        mov     byte [es:di], '1'
        inc     di
        mov     byte [es:di], 0
        inc     di
        loop    .short_entries
        mov     byte [es:di], 'X'
        inc     di
        mov     byte [es:di], '='
        inc     di
        mov     cx, 3584
        mov     al, 'A'
        rep     stosb
        mov     word [es:di], 0
%endif
        pop     es
        pop     di
        pop     cx
        pop     bx
        pop     ax

        mov     di, maximum_tail
        mov     byte [di], 126
        inc     di
        mov     cx, 62
.maximum_arguments:
        mov     byte [di], 'x'
        inc     di
        mov     byte [di], ' '
        inc     di
        loop    .maximum_arguments
        mov     word [di], 0x7878
        add     di, 2
        mov     byte [di], 13
        ret

build_malformed_environment:
        push    ax
        push    di
        push    es
        mov     ax, [environment_segment]
        mov     es, ax
        xor     di, di
        mov     byte [es:di], 0
        inc     di
        mov     byte [es:di], 'X'
        inc     di
        mov     byte [es:di], '='
        inc     di
        mov     byte [es:di], '1'
        inc     di
        mov     word [es:di], 0
        pop     es
        pop     di
        pop     ax
        ret

prepare_over_child:
        ; Reuse the same pathname for exact-fit and refusal children so the
        ; DOS-appended argv[0] trailer has identical stack cost.
        mov     ax, cs
        mov     ds, ax
        mov     es, ax
        mov     dx, startup_name
        mov     di, saved_name
        mov     ah, 0x56
        int     0x21
        jc      setup_failed
        mov     ax, cs
        mov     ds, ax
        mov     es, ax
        mov     dx, staging_name
        mov     di, startup_name
        mov     ah, 0x56
        int     0x21
        jc      setup_failed
        ret

child_failed:
        mov     si, child_failure_message
        mov     al, 0x11
        jmp     debug_exit
sentinel_failed:
        mov     dx, 0x00e9
        mov     al, [sentinel_fault]
        out     dx, al
        mov     si, sentinel_failure_message
        mov     al, 0x12
        jmp     debug_exit
path_guard_failed:
        mov     si, path_guard_failure_message
        mov     al, 0x14
        jmp     debug_exit
setup_failed:
        mov     si, setup_failure_message
        mov     al, 0x13
debug_exit:
        push    ax
        call    print_message
        pop     ax
        mov     dx, 0x00e9
        out     dx, al
        mov     dx, 0x00f4
        out     dx, al
        hlt
        jmp     $

print_message:
        lodsb
        test    al, al
        jz      .done
        mov     dx, 0x00e9
        out     dx, al
        jmp     print_message
.done:
        ret

%include "exec-paths.inc"
ordinary_tail:
        db ordinary_tail_end - ordinary_tail_data - 1
ordinary_tail_data:
        db 'one ', 34, 'two words', 34, ' a', 92, 34, 'b', 13
ordinary_tail_end:
maximum_tail: times 128 db 0
pass_message: db 'STARTUP-PASS', 13, 10, 0
child_failure_message: db 'CHILD-FAIL', 13, 10, 0
sentinel_failure_message: db 'SENTINEL-FAIL', 13, 10, 0
path_guard_failure_message: db 'PATH-GUARD-FAIL', 13, 10, 0
setup_failure_message: db 'SETUP-FAIL', 13, 10, 0
environment_segment: dw 0
child_psp_segment: dw 0
expected_bss: db 0
sentinel_fault: db 0
exec_parameters:
        dw 0
        dw 0, 0
        dw 0x005c, 0
        dw 0x006c, 0
