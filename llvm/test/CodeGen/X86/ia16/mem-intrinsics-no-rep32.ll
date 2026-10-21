; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 < %s | FileCheck %s
; IA-16 must not use 32-bit register operands. The legal 16-bit REP sequence
; may use DI and therefore has a DWARF CFI name of EDI in save annotations.
; CHECK-NOT: {{^[ \t]+[a-z][^#]*%e[csd]i}}
; CHECK-LABEL: clear:
; CHECK-NOT: {{^[ \t]+[a-z][^#]*%e[csd]i}}
; CHECK-LABEL: copy:
; CHECK-NOT: {{^[ \t]+[a-z][^#]*%e[csd]i}}
; CHECK: ret

target triple = "ia16-pc-msdos"
declare void @llvm.memset.p0.i16(ptr, i8, i16, i1 immarg)
declare void @llvm.memcpy.p0.p0.i16(ptr, ptr, i16, i1 immarg)
define void @clear(ptr %p) minsize {
  call void @llvm.memset.p0.i16(ptr %p, i8 0, i16 216, i1 false)
  ret void
}
define void @copy(ptr %p, ptr %q) minsize {
  call void @llvm.memcpy.p0.p0.i16(ptr %p, ptr %q, i16 216, i1 false)
  ret void
}
