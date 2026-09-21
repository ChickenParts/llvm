OUTPUT_FORMAT(elf32-i386)
ENTRY(_start)
SECTIONS {
  . = 0;
  .text : { *(.start) *(.text*) *(_TEXT*) }
  .data : { *(.rodata*) *(.data*) *(_DATA*) }
  .bss : { *(.bss*) *(_BSS*) *(COMMON) }
  /DISCARD/ : { *(.eh_frame*) *(.comment*) *(.note*) }
}
