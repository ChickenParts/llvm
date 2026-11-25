ENTRY(start)
SECTIONS {
  .text 0x7c00 : { *(.boot) *(.text.kernel.core) *(.text.stub) }
  .signature 0x7dfe : { SHORT(0xaa55) }
  /DISCARD/ : { *(.note.GNU-stack) }
}
