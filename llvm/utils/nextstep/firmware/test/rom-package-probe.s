// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
// Format fixture only; this is not a substitute monitor or boot acceptance.
.text
.globl _entry
.globl _enet_crc
.globl _monitor_crc
.long 0
.long _entry
.byte 0, 0, 15, 255, 255, 255
.long 0xffffffff, 0xffffffff
_enet_crc:
.long 0xffffffff
_monitor_crc:
.long 0x18c25014
_entry:
nop
rts
.data
.long 0x12345678
