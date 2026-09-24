ENTRY(_start)
SECTIONS {
  .anchors_bang 0 (NOLOAD) : { *(".*!") }
  .anchors_amp 0 (NOLOAD) : { *(".*&") }
  . = 0;
  .text : { *(.start) *(.text*) }
  .rodata : { *(.rodata*) }
  .data : { *(.data*) }
  .bss (NOLOAD) : { *(.bss*) *(COMMON) }
  /DISCARD/ : { *(.eh_frame*) *(.comment*) *(.note*) }
  ASSERT(. < 0xf000, "runtime exceeds boot loader capacity")
}
