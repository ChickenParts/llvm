        .text
        .globl func
func:
        ret

        .section .idata$5
__imp_func:
        .rva .Lhint_name

        .section .idata$4
        .rva .Lhint_name

        .section .idata$6
.Lhint_name:
        .short 0
        .asciz "func"

        .section .idata$7
        .rva MSVCRT20_IMPORT_DESCRIPTOR
        .rva __MSVCRT20_iname
