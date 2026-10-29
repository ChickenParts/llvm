| SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
.text
.globl _piece_bridge
_piece_bridge:
  jmp _check_piece
.globl _half_bridge
_half_bridge:
  move.w #0x1234,%d0
  rts
.globl _pair_bridge
_pair_bridge:
  move.l #0x12345678,%d0
  move.l #0x9abcdef0,%d1
  rts
.globl _float_bridge
_float_bridge:
  move.l #0x3fc00000,%d0
  rts
