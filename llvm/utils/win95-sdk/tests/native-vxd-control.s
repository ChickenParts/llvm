# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

        .section _LTEXT,"xr"
        .globl _ProbeControl
_ProbeControl:
        pushal
        pushl %esi
        pushl %eax
        calll _probe_dispatch
        addl $8, %esp
        movl %eax, 28(%esp)
        popal
        clc
        retl
