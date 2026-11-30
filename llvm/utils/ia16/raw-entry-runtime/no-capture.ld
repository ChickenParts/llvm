ENTRY(raw_entry)
SECTIONS {
  . = 0x7c00;
  .text : { KEEP(*(.text.entry)) *(.text .text.*) *(.rodata .rodata.*) }
  .data : { *(.data .data.*) }
  __raw_stack_end = 0x7000;
  .bss (NOLOAD) : { *(.bss .bss.*) *(COMMON) }
  ASSERT(SIZEOF(.bss) == 0, "no-capture runtime does not initialize BSS")
  /DISCARD/ : { *(.comment*) *(.note*) *(.eh_frame*) *(.llvm_addrsig) }
}
