; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 < %s | FileCheck %s

; Global variable access in 16-bit mode

@counter = internal global i16 0
@value = global i16 42

; Increment a global variable
define void @increment() #0 {
; CHECK-LABEL: increment:
; CHECK: incw counter
; CHECK: retw
  %v = load i16, ptr @counter
  %inc = add i16 %v, 1
  store i16 %inc, ptr @counter
  ret void
}

; Load a global variable
define i16 @get_counter() #0 {
; CHECK-LABEL: get_counter:
; CHECK: movw counter, %ax
; CHECK: retw
  %v = load i16, ptr @counter
  ret i16 %v
}

; Store to a global variable
define void @set_value(i16 %v) #0 {
; CHECK-LABEL: set_value:
; CHECK: movw {{.*}}, value
; CHECK: retw
  store i16 %v, ptr @value
  ret void
}

; Load from an external global
@ext = external global i16
define i16 @load_external() #0 {
; CHECK-LABEL: load_external:
; CHECK: movw ext, %ax
; CHECK: retw
  %v = load i16, ptr @ext
  ret i16 %v
}

; Address of a global (LEA or MOV immediate)
define ptr @get_address() #0 {
; CHECK-LABEL: get_address:
; CHECK: movw $counter, %ax
; CHECK: retw
  ret ptr @counter
}

attributes #0 = { nounwind }
