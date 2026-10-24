        .section .idata$2
        .globl MSVCRT20_IMPORT_DESCRIPTOR
MSVCRT20_IMPORT_DESCRIPTOR:
        .rva hname
        .long 0
        .long 0
        .rva __MSVCRT20_NAME
        .rva fthunk

        .section .idata$4
hname:
        .section .idata$5
fthunk:

        .section .idata$7
        .globl __MSVCRT20_NAME
__MSVCRT20_NAME:
        .asciz "MSVCRT20.dll"
