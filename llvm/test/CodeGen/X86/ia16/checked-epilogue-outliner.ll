; RUN: llc -O2 -mtriple=ia16-pc-msdos -mcpu=8086 -enable-machine-outliner=always -x86-ia16-outline-epilogues -separate-named-sections -verify-machineinstrs -filetype=obj %s -o %t.o
; RUN: llvm-readobj --relocations %t.o | FileCheck %s --check-prefix=RELOC
; RUN: llvm-readobj --sections %t.o | FileCheck %s --check-prefix=SECTIONS
; RUN: llc -O2 -mtriple=ia16-pc-msdos -mcpu=8086 -enable-machine-outliner=always -x86-ia16-outline-epilogues -separate-named-sections -verify-machineinstrs %s -o %t.s
; RUN: llvm-mc -triple=ia16-pc-msdos -filetype=obj %t.s -o %t.roundtrip.o
; RUN: llvm-readobj --relocations %t.roundtrip.o | FileCheck %s --check-prefix=RELOC
; RUN: FileCheck %s --check-prefix=TINY --input-file=%t.s
; RUN: llc -O2 -mtriple=ia16-pc-msdos -mcpu=8086 -enable-machine-outliner=always -verify-machineinstrs -filetype=obj %s -o %t.disabled.o
; RUN: llvm-readobj --relocations %t.disabled.o | FileCheck %s --check-prefix=NOOUTLINE --implicit-check-not=R_386_IA16_PCREL16_CHECKED
; RUN: sed 's/ section ".text.kernel.core"//' %s > %t.no-section.ll
; RUN: llc -O2 -mtriple=ia16-pc-msdos -mcpu=8086 -enable-machine-outliner=always -x86-ia16-outline-epilogues -verify-machineinstrs -filetype=obj %t.no-section.ll -o %t.no-section.o
; RUN: llvm-readobj --relocations %t.no-section.o | FileCheck %s --check-prefix=NOOUTLINE --implicit-check-not=R_386_IA16_PCREL16_CHECKED
; RUN: llc -O2 -mtriple=ia16-pc-msdos -mcpu=8086 -enable-machine-outliner=always -x86-ia16-outline-epilogues -x86-ia16-outline-section-prefix=.text. -function-sections -verify-machineinstrs -filetype=obj %t.no-section.ll -o %t.implicit.o
; RUN: llvm-readobj --relocations %t.implicit.o | FileCheck %s --check-prefix=RELOC
; RUN: llvm-readobj --sections %t.implicit.o | FileCheck %s --check-prefix=IMPLICIT
; RUN: llc -O2 -mtriple=ia16-pc-msdos -mcpu=8086 -enable-machine-outliner=always -x86-ia16-outline-epilogues -x86-ia16-outline-section-prefix=.text. -verify-machineinstrs -filetype=obj %t.no-section.ll -o %t.flat.o
; RUN: llvm-readobj --relocations %t.flat.o | FileCheck %s --check-prefix=RELOC
; RUN: sed 's/minsize optsize nounwind/minsize optsize nounwind uwtable/' %s > %t.unwind.ll
; RUN: llc -O2 -mtriple=ia16-pc-msdos -mcpu=8086 -enable-machine-outliner=always -x86-ia16-outline-epilogues -verify-machineinstrs -filetype=obj %t.unwind.ll -o %t.unwind.o
; RUN: llvm-readobj --relocations %t.unwind.o | FileCheck %s --check-prefix=NOOUTLINE --implicit-check-not=R_386_IA16_PCREL16_CHECKED
; RUN: sed 's/minsize optsize nounwind/minsize optsize/' %s > %t.maythrow.ll
; RUN: llc -O2 -mtriple=ia16-pc-msdos -mcpu=8086 -enable-machine-outliner=always -x86-ia16-outline-epilogues -verify-machineinstrs -filetype=obj %t.maythrow.ll -o %t.maythrow.o
; RUN: llvm-readobj --relocations %t.maythrow.o | FileCheck %s --check-prefix=NOOUTLINE --implicit-check-not=R_386_IA16_PCREL16_CHECKED
; RUN: sed 's/minsize optsize nounwind/optsize nounwind/' %s > %t.not-minsize.ll
; RUN: llc -O2 -mtriple=ia16-pc-msdos -mcpu=8086 -enable-machine-outliner=always -x86-ia16-outline-epilogues -verify-machineinstrs -filetype=obj %t.not-minsize.ll -o %t.not-minsize.o
; RUN: llvm-readobj --relocations %t.not-minsize.o | FileCheck %s --check-prefix=NOOUTLINE --implicit-check-not=R_386_IA16_PCREL16_CHECKED
; RUN: sed '/^define /s/^define /define weak /' %s > %t.weak.ll
; RUN: llc -O2 -mtriple=ia16-pc-msdos -mcpu=8086 -enable-machine-outliner=always -x86-ia16-outline-epilogues -verify-machineinstrs -filetype=obj %t.weak.ll -o %t.weak.o
; RUN: llvm-readobj --relocations %t.weak.o | FileCheck %s --check-prefix=NOOUTLINE --implicit-check-not=R_386_IA16_PCREL16_CHECKED
; RUN: sed '/^define /s/addrspace(1)/addrspace(6)/' %s > %t.far.ll
; RUN: llc -O2 -mtriple=ia16-pc-msdos -mcpu=8086 -enable-machine-outliner=always -x86-ia16-outline-epilogues -verify-machineinstrs %t.far.ll -o - | FileCheck %s --check-prefix=FAR
; RUN: sed '/^define.*@b(/s/.text.kernel.core/.text.kernel.other/' %s > %t.different.ll
; RUN: llc -O2 -mtriple=ia16-pc-msdos -mcpu=8086 -enable-machine-outliner=always -x86-ia16-outline-epilogues -verify-machineinstrs -filetype=obj %t.different.ll -o %t.different.o
; RUN: llvm-readobj --relocations %t.different.o | FileCheck %s --check-prefix=DIFFERENT --implicit-check-not=R_386_IA16_PCREL16_CHECKED
; RUN: sed '/^define.*@c(/s/.text.kernel.core/.text.kernel.third/' %t.different.ll > %t.prefix.ll
; RUN: llc -O2 -mtriple=ia16-pc-msdos -mcpu=8086 -enable-machine-outliner=always -x86-ia16-outline-epilogues -x86-ia16-outline-section-prefix=.text.kernel. -verify-machineinstrs -filetype=obj %t.prefix.ll -o %t.prefix.o
; RUN: llvm-readobj --relocations %t.prefix.o | FileCheck %s --check-prefix=RELOC
; RUN: llvm-readobj --sections %t.prefix.o | FileCheck %s --check-prefix=PREFIX
; RELOC-COUNT-3: R_386_IA16_PCREL16_CHECKED
; SECTIONS-COUNT-4: Name: .text.kernel.core (
; NOOUTLINE: R_386_PC16 f
; FAR-COUNT-3: R_386_IA16_PCREL16_CHECKED, OUTLINED_FUNCTION_0
; FAR-LABEL: OUTLINED_FUNCTION_0:
; FAR: lretw
; IMPLICIT: Name: .text.outlined (
; PREFIX: Name: .text.kernel.outlined (
; DIFFERENT: R_386_IA16_PCREL16_CHECKED
; DIFFERENT: R_386_IA16_PCREL16_CHECKED
; TINY-LABEL: tiny1:
; TINY-NOT: R_386_IA16_PCREL16_CHECKED
; TINY: retw
; TINY-LABEL: tiny2:
; TINY-NOT: R_386_IA16_PCREL16_CHECKED
; TINY: retw

target datalayout = "e-m:e-P1-p:16:16-p1:16:16-p2:16:16-p3:32:16:16:16-p4:32:16-p5:16:16-p6:32:16-p7:16:16-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-A2-n8:16-S16"
target triple = "ia16-pc-msdos"
declare x86_watcallcc i16 @f(ptr, i16) addrspace(1) nounwind

define x86_watcallcc i16 @a(i16 %x, i16 %y) addrspace(1) #0 section ".text.kernel.core" {
 %p = alloca [4 x i16], align 2, addrspace(2)
 %q = addrspacecast ptr addrspace(2) %p to ptr
 store i16 %x, ptr %q
 %r = getelementptr i16, ptr %q, i16 1
 store i16 %y, ptr %r
 %m = call x86_watcallcc addrspace(1) i16 @f(ptr %q, i16 4)
 %n = call x86_watcallcc addrspace(1) i16 @f(ptr %q, i16 %x)
 %s = add i16 %m, %y
 %t = add i16 %s, %n
 ret i16 %t
}
define x86_watcallcc i16 @b(i16 %x, i16 %y) addrspace(1) #0 section ".text.kernel.core" {
 %p = alloca [4 x i16], align 2, addrspace(2)
 %q = addrspacecast ptr addrspace(2) %p to ptr
 store i16 %y, ptr %q
 %r = getelementptr i16, ptr %q, i16 1
 store i16 %x, ptr %r
 %m = call x86_watcallcc addrspace(1) i16 @f(ptr %q, i16 3)
 %n = call x86_watcallcc addrspace(1) i16 @f(ptr %q, i16 %y)
 %s = add i16 %m, %x
 %t = sub i16 %s, %n
 ret i16 %t
}
define x86_watcallcc i16 @c(i16 %x, i16 %y) addrspace(1) #0 section ".text.kernel.core" {
 %p = alloca [4 x i16], align 2, addrspace(2)
 %q = addrspacecast ptr addrspace(2) %p to ptr
 store i16 %x, ptr %q
 %r = getelementptr i16, ptr %q, i16 1
 store i16 %x, ptr %r
 %m = call x86_watcallcc addrspace(1) i16 @f(ptr %q, i16 2)
 %n = call x86_watcallcc addrspace(1) i16 @f(ptr %q, i16 %x)
 %s = xor i16 %m, %y
 %t = xor i16 %s, %n
 ret i16 %t
}
define i16 @tiny1(i16 %x) addrspace(1) #0 section ".text.kernel.core" {
 ret i16 %x
}
define i16 @tiny2(i16 %x) addrspace(1) #0 section ".text.kernel.core" {
 ret i16 %x
}
attributes #0 = { minsize optsize nounwind "frame-pointer"="all" "target-cpu"="8086" "target-features"="+16bit-mode,-32bit-mode,-64bit-mode,-isa-386" }
