# Win95 Device Descriptor Block. Ordinal 1 points at this structure.
        .section _LDATA,"dw"
        .p2align 2
        .ifdef FILLER
        .globl _FILLVXD_DDB
_FILLVXD_DDB:
        .else
        .globl _LLDVXD_DDB
_LLDVXD_DDB:
        .endif
        .long 0                     # next
        .short 0x0400, 0            # SDK version, undefined device ID
        .byte 1, 0                  # major, minor
        .short 0                    # flags
        .ifdef FILLER
        .ascii "FILLVXD "
        .else
        .ascii "LLDVXD  "
        .endif
        .long 0x7fffffff            # initialization order
        .long _vxd_control
        .long 0, 0, 0, 0            # optional API entries and selectors
        .long 0, 0                  # reference data and service table
        .long 0, 0                  # service count and Win32 service table
        .long 0x50726576, 0x50       # DDK's initial previous-link marker and size
        .long 0x52737631, 0x52737632, 0x52737633
        .ifdef FILLER
        .space 0x8000, 1            # occupy a different number of loader pages
        .endif
