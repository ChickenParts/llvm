; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O2 -verify-machineinstrs < %s -o /dev/null

; Exercise repeated byte extraction through MachineCSE and the real register
; allocator. SI/DI/BP/SP must never be treated as encodable byte registers.

define i16 @repeated_low_bytes(i16 %x, i16 %y, ptr %p) {
entry:
  %x8 = trunc i16 %x to i8
  %y8 = trunc i16 %y to i8
  %a = add i8 %x8, %y8
  store volatile i8 %a, ptr %p
  %b = add i8 %x8, %y8
  %bz = zext i8 %b to i16
  ret i16 %bz
}
