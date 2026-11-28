        .section _LTEXT,"xr"
        .globl _vxd_control
_vxd_control:
        cmpl $0x23, %eax            # W32_DEVICEIOCONTROL
        je .Lioctl
        cmpl $1, %eax               # Device_Init
        je .Linit
        cmpl $0x1b, %eax            # Sys_Dynamic_Device_Init
        je .Linit
        cmpl $0x1c, %eax            # Sys_Dynamic_Device_Exit
        je .Lexit
        clc
        retl
.Linit:
        pushal
        calll _vxd_initialize
        testl %eax, %eax
        popal
        jnz .Linit_failed
.Lexit:
        movl $1, %eax
        clc
        retl
.Linit_failed:
        stc
        retl
.Lioctl:
        pushl %ecx
        pushl %edx
        pushl %esi
        calll _vxd_request
        addl $4, %esp
        popl %edx
        popl %ecx
        clc
        retl

        .ifdef LE_GUEST_TRACE
        .globl _vxd_putc
_vxd_putc:
        movb 4(%esp), %al
        outb %al, $0xe9
        retl
        .endif
