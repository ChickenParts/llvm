ENTRY(_start)
SECTIONS {
    . = 0x7C00;
    .text : { *(.text) }
    .rodata : { *(.rodata*) }
    .data : { *(.data) }
    .bss : { *(.bss) }
    . = 0x7DFE;
    .sig : { SHORT(0xAA55) }
}
