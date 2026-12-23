; REQUIRES: x86
; RUN: llvm-as %s -o %t.bc
; RUN: ld.lld -m elf_ia16 -Ttext=0x1200 -Tdata=0x2000 %t.bc -o %t.explicit
; RUN: llvm-readobj --file-headers %t.explicit | FileCheck %s --check-prefix=HEADER
; RUN: llvm-objdump -s --section=.data %t.explicit | FileCheck %s --check-prefix=DATA
; RUN: ld.lld -Ttext=0x1200 -Tdata=0x2000 %t.bc -o %t.inferred
; RUN: llvm-objdump -s --section=.data %t.inferred | FileCheck %s --check-prefix=DATA
; RUN: llvm-ar crs %t.a %t.bc
; RUN: ld.lld -m elf_ia16 -Ttext=0x1200 -Tdata=0x2000 %t.a -o %t.archive
; RUN: llvm-objdump -s --section=.data %t.archive | FileCheck %s --check-prefix=DATA
;
; Unlike native EM_386 input, bitcode retains enough information to reject
; mixing the IA-16 and i386 C ABIs even though their ELF machine IDs agree.
; RUN: not ld.lld -m elf_i386 %t.bc -o /dev/null 2>&1 | FileCheck %s --check-prefix=I386-ABI
; RUN: echo 'target triple = "i386-unknown-linux-gnu"' > %t.i386.ll
; RUN: echo 'target datalayout = "e-m:e-p:32:32-i64:64-n8:16:32-S128"' >> %t.i386.ll
; RUN: echo 'define void @_start() { ret void }' >> %t.i386.ll
; RUN: llvm-as %t.i386.ll -o %t.i386.bc
; RUN: not ld.lld -m elf_ia16 %t.i386.bc -o /dev/null 2>&1 | FileCheck %s --check-prefix=IA16-ABI
; I386-ABI: error: {{.*}}is incompatible with elf_i386
; IA16-ABI: error: {{.*}}is incompatible with elf_ia16
;
; Bitcode and the native object produced by LTO must agree on EM_386. Without
; -m, the bitcode triple also provides the independent IA-16 link-mode choice.
; A segment relocation distinguishes that mode from ordinary i386 linkage.
;
; HEADER: Format: elf32-i386
; HEADER: Machine: EM_386
; DATA: Contents of section .data:
; DATA-NEXT: 2000 2001

target datalayout = "e-m:e-P1-p:16:16-p1:16:16-p2:16:16-p3:32:16:16:16-p4:32:16-p5:16:16-p6:32:16-p7:16:16-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-A2-n8:16-S16"
target triple = "ia16-none-elf"
module asm ".pushsection .data,\22aw\22,@progbits"
module asm ".word 0"
module asm ".reloc .-2, R_386_SEG16, _start"
module asm ".popsection"

define void @_start() {
  ret void
}
