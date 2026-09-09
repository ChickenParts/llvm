ENTRY(_start)
SECTIONS {
 . = 0;
 .text : { *(.start) *(.text*) }
 .rodata : { *(.rodata*) }
 .data : { *(.data*) }
 .bss : { *(.bss*) *(COMMON) }
 /DISCARD/ : { *(.comment) *(.note*) *(.eh_frame*) }
 ASSERT(. < 0xe000, "test payload exceeds boot loader capacity")
}
