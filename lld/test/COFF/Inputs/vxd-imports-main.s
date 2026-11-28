.section _LTEXT,"xr"
.globl SampleControl
SampleControl:
  call _ImportByName
  call _ImportByOrdinal
  ret

.section _LDATA,"dw"
.globl VxdImportSlots
VxdImportSlots:
  .long _ImportByName+4
  .long _ImportByOrdinal-4
  .long _ImportByName
  .long _ImportByOrdinal

.comm VxdState,16,4
