/* Boot sector linker script — flat binary at 0x7C00 */
ENTRY(_start)
SECTIONS
{
    . = 0x7C00;
    .text : { *(.text) *(.text.*) }
    .rodata : { *(.rodata) *(.rodata.*) }
    .data : { *(.data) }
    .bss : { *(.bss) }

    /* Boot signature at byte 510 */
    . = 0x7C00 + 510;
    .sig : { SHORT(0xAA55) }
}
