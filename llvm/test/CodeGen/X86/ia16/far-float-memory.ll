; RUN: llc -mtriple=ia16-none-elf -target-abi=compact -mcpu=8086 -O0 -filetype=obj %s -o /dev/null
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 %s -o - | FileCheck %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 -filetype=obj %s -o /dev/null
; RUN: llc -mtriple=ia16-none-elf -mcpu=80386 -O2 -filetype=obj %s -o /dev/null

; Far memory is transferred as integer words, then bitcast to the floating
; value. Integer shifts and extensions must never take floating operands.
define float @load_float(ptr addrspace(3) %p) {
; CHECK-LABEL: load_float:
; CHECK: movw
; CHECK: %es:
  %v = load float, ptr addrspace(3) %p, align 2
  ret float %v
}
define void @store_float(ptr addrspace(3) %p, float %v) {
; CHECK-LABEL: store_float:
; CHECK: movw
; CHECK: %es:
  store float %v, ptr addrspace(3) %p, align 2
  ret void
}
define double @extend_float(ptr addrspace(3) %p) {
  %v = load float, ptr addrspace(3) %p, align 2
  %r = fpext float %v to double
  ret double %r
}
define void @truncate_double(ptr addrspace(3) %p, double %v) {
  %r = fptrunc double %v to float
  store float %r, ptr addrspace(3) %p, align 2
  ret void
}

; The compact model makes the default pointer far as well.
define float @load_default(ptr %p) {
  %v = load float, ptr %p, align 2
  ret float %v
}
define void @store_default(ptr %p, float %v) {
  store float %v, ptr %p, align 2
  ret void
}
