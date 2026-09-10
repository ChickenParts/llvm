/* The named segment operands are linear link-time bases.  Their SEGELF `!`
   companions are the symbols consumed by R_386_SEG16.  Both bases name the
   fixture's load-time CS paragraph (0x1000), so the linear value is 0x10000. */
__raw_stack_segment = 0x10000;
__raw_stack_segment! = __raw_stack_segment;
__raw_data_segment = 0x10000;
__raw_data_segment! = __raw_data_segment;

ENTRY(_start)
SECTIONS {
  . = 0;
  .text : { *(.start) *(.text*) }
  .rodata : { *(.rodata*) }
  .data : { *(.data*) }
  .bss (NOLOAD) : { *(.bss*) *(COMMON) }
  ASSERT(. < 0x8000, "payload overlaps scratch")
  . = 0x9000;
  .scratch (NOLOAD) : { __raw_snapshot_scratch = .; . += 28; }
  ASSERT(SIZEOF(.scratch) == 28, "snapshot scratch size")
  __raw_stack_end = 0xf000;
  /DISCARD/ : { *(.comment) *(.note*) *(.eh_frame*) }
}
