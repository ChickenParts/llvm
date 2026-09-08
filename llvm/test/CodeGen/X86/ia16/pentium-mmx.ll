; RUN: llc -mtriple=ia16-none-elf -mcpu=pentium-mmx -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=pentium_mmx -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=pentium-mmx -verify-machineinstrs -filetype=obj < %s -o %t.hyphen.o
; RUN: llvm-objdump -d %t.hyphen.o | FileCheck %s --check-prefix=OBJECT
; RUN: llc -mtriple=ia16-none-elf -mcpu=80586 -mattr=+mmx -verify-machineinstrs -filetype=obj < %s -o %t.feature.o
; RUN: llvm-objdump -d %t.feature.o | FileCheck %s --check-prefix=OBJECT

; CHECK-LABEL: add_words:
; CHECK-NOT: %e{{(ax|bx|cx|dx|si|di|bp|sp)}}
; CHECK: movq
; CHECK-NOT: %e{{(ax|bx|cx|dx|si|di|bp|sp)}}
; CHECK: paddw
; CHECK-NOT: %e{{(ax|bx|cx|dx|si|di|bp|sp)}}
; CHECK: movq
; CHECK-NOT: %e{{(ax|bx|cx|dx|si|di|bp|sp)}}
; CHECK: emms
; CHECK-NOT: %e{{(ax|bx|cx|dx|si|di|bp|sp)}}

; OBJECT: movq
; OBJECT: movq
; OBJECT: paddw
; OBJECT: movq
; OBJECT: emms

target triple = "ia16-none-elf"

declare <1 x i64> @llvm.x86.mmx.padd.w(<1 x i64>, <1 x i64>) nounwind readnone
declare void @llvm.x86.mmx.emms() nounwind

define void @add_words(ptr %destination, ptr %left, ptr %right) {
entry:
  %left.value = load <1 x i64>, ptr %left, align 8
  %right.value = load <1 x i64>, ptr %right, align 8
  %sum = call <1 x i64> @llvm.x86.mmx.padd.w(
      <1 x i64> %left.value, <1 x i64> %right.value)
  store <1 x i64> %sum, ptr %destination, align 8
  call void @llvm.x86.mmx.emms()
  ret void
}
