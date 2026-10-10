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
  ASSERT(. < 0x8000, "payload overlaps DS sentinel range")
  /DISCARD/ : { *(.comment) *(.note*) *(.eh_frame*) }
}
