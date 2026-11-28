.section _FIXUP,"dw"
.globl CrossPageVxdFixup
CrossPageVxdFixup:
  .space 4093, 0
  .long SampleControl+4
