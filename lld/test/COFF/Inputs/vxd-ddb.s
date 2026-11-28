# A compact DDK-style Device Descriptor Block. It deliberately lives in its
# own object so vxd-static.def must root this archive member through ordinal 1.

.section _LDATA,"dw"
.globl _SAMPLE_DDB
_SAMPLE_DDB:
  .long 0                         # DDB_Next
  .short 0x0400                   # DDB_SDK_Version
  .short 0x0489                   # DDB_Req_Device_Number
  .byte 1, 2                      # device major/minor version
  .short 0                        # DDB_Flags
  .ascii "SAMPLE  "               # DDB_Name, eight space-padded bytes
  .long 0                         # DDB_Init_Order
  .long SampleControl+4           # positive COFF addend; cross-object DIR32
  .long 0                         # DDB_V86_API_Proc
  .long 0                         # DDB_PM_API_Proc
  .long 0                         # DDB_V86_API_CSIP
  .long 0                         # DDB_PM_API_CSIP
  .long VxdState-4                # negative COFF addend; cross-object DIR32
  .long 0                         # DDB_Service_Table_Ptr
  .long 0                         # DDB_Service_Table_Size
  .long 0                         # DDB_Win32_Service_Table
