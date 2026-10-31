; RUN: opt -passes=lower-emutls -S %s | FileCheck %s --check-prefix=IR
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=compact -emulated-tls -O0 -verify-machineinstrs %s -o - | FileCheck %s --check-prefixes=ASM,NEAR
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=large -emulated-tls -O2 -verify-machineinstrs %s -o - | FileCheck %s --check-prefixes=ASM,FAR
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=compact -emulated-tls -O2 -verify-machineinstrs -filetype=obj %s -o %t.o
; RUN: llvm-readobj -r %t.o | FileCheck %s --check-prefix=RELOC
;
; The control matches the C far-data resolver: four 32-bit fields at offsets
; 0, 4, 8 and 12. Its address and the returned TLS address are far data pointers;
; resolver call distance follows the independent code model.
target datalayout = "e-m:e-P1-p:32:16-p1:16:16-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16-i32:16-i64:16-f32:16-f64:16-a:0:16-A2-n8:16-S16"
@initialized = thread_local addrspace(3) global i16 23, align 2
@zero = thread_local addrspace(3) global i16 0, align 2

; IR: type { i32, i32, ptr addrspace(3), ptr addrspace(3) }
; IR: @__emutls_v.initialized = addrspace(3) global {{.*}} { i32 2, i32 2, ptr addrspace(3) null, ptr addrspace(3) @__emutls_t.initialized }, align 2
; IR: @__emutls_t.initialized = addrspace(3) constant i16 23, align 2
; IR: @__emutls_v.zero = addrspace(3) global {{.*}} { i32 2, i32 2, ptr addrspace(3) null, ptr addrspace(3) null }, align 2
; ASM-LABEL: address:
; ASM-DAG: $__emutls_v.initialized-
; ASM-DAG: __emutls_v.initialized!"@SEG16
; NEAR: callw __emutls_get_address
; FAR: lcallw $"__emutls_get_address!"@SEG16, $__emutls_get_address
; NEAR: retw
; FAR: lretw
; ASM-LABEL: read_zero:
; ASM: movw %dx, %es
; ASM: movw %es:
; ASM: .section .fardata.__emutls_v.initialized
; ASM: __emutls_v.initialized:
; ASM: .long 2
; ASM: .long 2
; ASM: .long 0
; ASM: __emutls_t.initialized
; RELOC-DAG: R_386_SEG16 __emutls_v.initialized!
; RELOC-DAG: R_386_16 __emutls_v.initialized
; RELOC-DAG: R_386_SEG16 __emutls_t.initialized!
define ptr addrspace(3) @address() addrspace(1) {
  %p = call addrspace(1) ptr addrspace(3) @llvm.threadlocal.address.p3(ptr addrspace(3) @initialized)
  ret ptr addrspace(3) %p
}

define i16 @read_zero() addrspace(1) {
  %p = call addrspace(1) ptr addrspace(3) @llvm.threadlocal.address.p3(ptr addrspace(3) @zero)
  %v = load volatile i16, ptr addrspace(3) %p, align 2
  ret i16 %v
}

declare ptr addrspace(3) @llvm.threadlocal.address.p3(ptr addrspace(3)) addrspace(1)
