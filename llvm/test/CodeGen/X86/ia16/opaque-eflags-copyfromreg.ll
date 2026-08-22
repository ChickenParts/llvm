; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 \
; RUN:   -verify-machineinstrs < %s -o /dev/null
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O2 \
; RUN:   -verify-machineinstrs < %s -o /dev/null
;
; A compare produces target-internal EFLAGS state represented as i32. IA-16
; must keep that physical state out of virtual registers without making general
; i32 values legal or tripping InstrEmitter::EmitCopyFromReg.

@byte = global i8 0, align 1

define i16 @opaque_eflags_copyfromreg() #0 {
entry:
  %value = load i8, ptr @byte, align 1
  %wide = zext i8 %value to i16
  %equal = icmp eq i16 %wide, 1
  %result = select i1 %equal, i16 1, i16 0
  ret i16 %result
}

attributes #0 = { "target-cpu"="8086" "target-features"="+16bit-mode,-32bit-mode,-64bit-mode" }
