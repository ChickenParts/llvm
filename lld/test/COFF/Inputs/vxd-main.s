.section _LTEXT,"xr"
.globl SampleControl
SampleControl:
  call LocalControl
  call OtherControl
  ret

LocalControl:
  ret

.section _OTHER,"xr"
.globl OtherControl
OtherControl:
  ret

.section _LDATA,"dw"
.globl VxdInitialized
VxdInitialized:
  .long 0x12345678

.comm VxdState,16,4
