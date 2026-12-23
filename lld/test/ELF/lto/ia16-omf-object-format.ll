; REQUIRES: x86
; Reduced from Clang IR for the issue-72 plain C reproducer.
; RUN: llvm-as %s -o %t.bc
; RUN: opt -module-summary %t.bc -o %t.full.bc
; RUN: ld.lld -m elf_ia16 --entry=entry --lto-obj-path=%t.full.o %t.full.bc -o %t.full.elf
; RUN: llvm-readobj --file-headers %t.full.o | FileCheck %s --check-prefix=OMF
; RUN: llvm-readobj --file-headers %t.full.elf | FileCheck %s --check-prefix=ELF
; RUN: llvm-objdump --triple=ia16-unknown-elf -d %t.full.elf | FileCheck %s --check-prefix=CPU8086
;
; RUN: opt -thinlto-bc %t.bc -o %t.thin.bc
; RUN: ld.lld -m elf_ia16 --entry=entry --thinlto-cache-dir=%t.cache --lto-obj-path=%t.thin.o %t.thin.bc -o %t.thin.elf
; RUN: llvm-readobj --file-headers %t.thin.o | FileCheck %s --check-prefix=OMF
; RUN: llvm-readobj --file-headers %t.thin.elf | FileCheck %s --check-prefix=ELF
; RUN: ld.lld -m elf_ia16 --entry=entry --thinlto-cache-dir=%t.cache --lto-obj-path=%t.thin.cached.o %t.thin.bc -o %t.thin.cached.elf
; RUN: llvm-readobj --file-headers %t.thin.cached.o | FileCheck %s --check-prefix=OMF
; RUN: llvm-readobj --file-headers %t.thin.cached.elf | FileCheck %s --check-prefix=ELF
;
; OMF: Format: OMF-i86
; ELF: Format: elf32-i386
; ELF: Machine: EM_386
; CPU8086: <entry>:
; CPU8086: incw %ax
; CPU8086: retw

source_filename = "plain.c"
target datalayout = "e-m:e-P1-p:16:16-p1:16:16-p2:16:16-p3:32:16:16:16-p4:32:16-p5:16:16-p6:32:16-p7:16:16-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-A2-n8:16-S16"
target triple = "ia16-pc-none-omf"

define i16 @entry(i16 noundef %0) addrspace(1) #0 !guid !5 {
  %2 = alloca i16, align 2, addrspace(2)
  %3 = addrspacecast ptr addrspace(2) %2 to ptr
  store i16 %0, ptr %3, align 2
  %4 = load i16, ptr %3, align 2
  %5 = add nsw i16 %4, 1
  ret i16 %5
}

attributes #0 = { noinline nounwind optnone "frame-pointer"="all" "min-legal-vector-width"="0" "no-builtins" "no-trapping-math"="true" "stack-protector-buffer-size"="8" "target-cpu"="8086" "target-features"="+16bit-mode,-32bit-mode,-64bit-mode" }

!llvm.module.flags = !{!0, !1}
!llvm.ident = !{!4}

!0 = !{i32 1, !"wchar_size", i32 2}
!1 = !{i32 7, !"frame-pointer", i32 2}
!4 = !{!"clang version 24.0.0git (IA16 OMF LTO regression)"}
!5 = !{i64 6910751087267889936}
