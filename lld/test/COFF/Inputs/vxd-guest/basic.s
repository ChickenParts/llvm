# A single-object retail loader control. Use dynamic.def and probe.c built
# with BASIC_VXD. The descriptor control pointer and the addresses returned
# by the query are load-time relocations.
        .section _LTEXT,"xr"
        .p2align 2
        .globl _LLDVXD_DDB
_LLDVXD_DDB:
        .long 0
        .short 0x0400, 0
        .byte 1, 0
        .short 0
        .ascii "LLDVXD  "
        .long 0x80000000
        .long Control
        .space 32
        .long 0x50726576, 0x50, 0x52737631, 0x52737632, 0x52737633

Control:
        cmpl $0x23, %eax
        je .Lio
        movl $1, %eax
        clc
        retl
.Lio:
        movl 12(%esi), %eax
        cmpl $1, %eax
        je .Lquery
        xorl %eax, %eax
        clc
        retl
.Lquery:
        cmpl $20, 28(%esi)
        jb .Linvalid
        pushl %ecx
        movl 24(%esi), %ecx
        movl $0x37c048bf, 0(%ecx)
        movl $_LLDVXD_DDB, 4(%ecx)
        movl $0, 8(%ecx)
        movl $Control, 12(%ecx)
        movl $1, 16(%ecx)
        movl 32(%esi), %ecx
        movl $20, (%ecx)
        popl %ecx
        xorl %eax, %eax
        clc
        retl
.Linvalid:
        movl $87, %eax
        clc
        retl
