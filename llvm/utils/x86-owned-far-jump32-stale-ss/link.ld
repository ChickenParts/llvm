OUTPUT_FORMAT(elf32-i386)
ENTRY(image_far_pointer)
SECTIONS
{
  . = 0x00010000;
  .text : { KEEP(*(.text.start)) *(.text*) *(.rodata*) }
  .data : { *(.data*) }
  .bss 0x00011000 (NOLOAD) : { *(.bss*) *(COMMON) }
  .provider_stack 0x00020000 (NOLOAD) :
  {
    . = . + 0x1000;
    provider_stack_top = .;
  }
  /DISCARD/ : { *(.comment) *(.note*) *(.eh_frame*) }
}
