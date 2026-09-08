; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O2 -verify-machineinstrs < %s -o /dev/null
; RUN: llc -mtriple=ia16-none-elf -mcpu=80186 -O2 -verify-machineinstrs < %s -o /dev/null
;
; The legal i8 register class is AL/BL/CL/DL.  Scheduling and register
; allocation must not construct inconsistent pressure sets or widen byte values
; to SI/DI/BP/SP.

define i8 @add8(i8 %a, i8 %b, i8 %c, i8 %d) {
entry:
  %ab = add i8 %a, %b
  %cd = add i8 %c, %d
  %r = xor i8 %ab, %cd
  ret i8 %r
}

define i8 @byte_pressure(ptr %p, i16 %n) {
entry:
  %p0 = getelementptr i8, ptr %p, i16 %n
  %p1 = getelementptr i8, ptr %p0, i16 1
  %p2 = getelementptr i8, ptr %p0, i16 2
  %p3 = getelementptr i8, ptr %p0, i16 3
  %a = load i8, ptr %p0, align 1
  %b = load i8, ptr %p1, align 1
  %c = load i8, ptr %p2, align 1
  %d = load i8, ptr %p3, align 1
  %ab = add i8 %a, %b
  %cd = add i8 %c, %d
  %r = add i8 %ab, %cd
  ret i8 %r
}
