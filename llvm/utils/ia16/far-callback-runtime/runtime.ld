OUTPUT_FORMAT(elf32-i386)
ENTRY(_start)

SECTIONS
{
  . = 0;
  .text : { *(.start) *(.text*) *(.fartext*) }
  .rodata : { *(.rodata*) }
  .data : { *(.data*) }
  .bss : { *(.bss*) *(COMMON) }
  .private_stack (NOLOAD) : {
    . = ALIGN(2);
    private_guard_lo = .;
    . += 2;
    private_bottom = .;
    . += 0x400;
    private_top = .;
    private_guard_hi = .;
    . += 2;
    private_scratch = .;
    . += 12;
  }
  /DISCARD/ : { *(.eh_frame*) *(.comment*) *(.note*) }
}
