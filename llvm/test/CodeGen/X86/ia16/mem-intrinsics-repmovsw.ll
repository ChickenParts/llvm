; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-windows-elf -mcpu=8086 -O2 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 -stop-after=finalize-isel -verify-machineinstrs < %s | FileCheck %s --check-prefix=MIR
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 -verify-machineinstrs < %s | FileCheck %s --check-prefix=MIXED

; Minimum-size IA-16 memcpy lowering may use 16-bit REP MOVSW. Keep segment
; address spaces, 8086 register width, callee-saved SI/DI, and non-memcpy cases
; visible in the output checks below.

target triple = "ia16-pc-msdos"
target datalayout = "e-m:e-P1-p:16:16-p1:16:16-p2:16:16-p3:32:16-p4:16:16-p5:16:16-p6:32:16-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-A2-n8:16-S16"

declare void @llvm.memcpy.p0.p0.i16(ptr nocapture writeonly, ptr nocapture readonly, i16, i1 immarg)
declare void @llvm.memcpy.p2.p2.i16(ptr addrspace(2) nocapture writeonly, ptr addrspace(2) nocapture readonly, i16, i1 immarg)
declare void @llvm.memcpy.p2.p0.i16(ptr addrspace(2) nocapture writeonly, ptr nocapture readonly, i16, i1 immarg)
declare void @llvm.memcpy.p0.p2.i16(ptr nocapture writeonly, ptr addrspace(2) nocapture readonly, i16, i1 immarg)
declare void @llvm.memcpy.p3.p3.i16(ptr addrspace(3) nocapture writeonly, ptr addrspace(3) nocapture readonly, i16, i1 immarg)
declare void @llvm.memmove.p0.p0.i16(ptr nocapture writeonly, ptr nocapture readonly, i16, i1 immarg)

define void @copy_near(ptr %dst, ptr %src) minsize {
; CHECK-LABEL: copy_near:
; CHECK: pushw %di
; CHECK: pushw %si
; CHECK: cld
; CHECK: rep{{[; ]}}movsw
; CHECK: popw %si
; CHECK: popw %di
; CHECK-NOT: %ecx
; CHECK-NOT: %esi
; CHECK-NOT: %edi
; MIR-LABEL: name: copy_near
; MIR: CLD implicit-def $df
; MIR: REP_MOVSW_16 {{.*}}implicit $cx, implicit $di, implicit $si, implicit $ds, implicit $es, implicit $df
  call void @llvm.memcpy.p0.p0.i16(ptr align 2 %dst, ptr align 2 %src,
                                  i16 20, i1 false)
  ret void
}

define void @copy_stack(ptr addrspace(2) %dst, ptr addrspace(2) %src) minsize {
; CHECK-LABEL: copy_stack:
; CHECK: movw %es, %ax
; CHECK: movw %ds, %dx
; CHECK: pushw %ss
; CHECK: popw %es
; CHECK: pushw %ss
; CHECK: popw %ds
; CHECK: cld
; CHECK: rep{{[; ]}}movsw
; CHECK: movw %dx, %ds
; CHECK: movw %ax, %es
  call void @llvm.memcpy.p2.p2.i16(ptr addrspace(2) align 2 %dst,
                                   ptr addrspace(2) align 2 %src,
                                   i16 20, i1 false)
  ret void
}

define void @copy_near_to_stack(ptr addrspace(2) %dst, ptr %src) minsize {
; CHECK-LABEL: copy_near_to_stack:
; CHECK: movw %es, %ax
; CHECK: pushw %ss
; CHECK: popw %es
; CHECK: cld
; CHECK: rep{{[; ]}}movsw
; CHECK: movw %ax, %es
  call void @llvm.memcpy.p2.p0.i16(ptr addrspace(2) align 2 %dst,
                                   ptr align 2 %src, i16 20, i1 false)
  ret void
}

define void @copy_stack_to_near(ptr %dst, ptr addrspace(2) %src) minsize {
; CHECK-LABEL: copy_stack_to_near:
; CHECK: movw %es, %ax
; CHECK: movw %ds, %dx
; CHECK: pushw %ds
; CHECK: popw %es
; CHECK: pushw %ss
; CHECK: popw %ds
; CHECK: cld
; CHECK: rep{{[; ]}}movsw
; CHECK: movw %dx, %ds
; CHECK: movw %ax, %es
  call void @llvm.memcpy.p0.p2.i16(ptr align 2 %dst,
                                   ptr addrspace(2) align 2 %src,
                                   i16 20, i1 false)
  ret void
}

define void @copy_odd_size_align16(ptr %dst, ptr %src) minsize {
; CHECK-LABEL: copy_odd_size_align16:
; CHECK: cld
; CHECK: movw $10, %cx
; CHECK: rep{{[; ]}}movsw
; CHECK: movw %ax, %es
; CHECK: movb
; MIR-LABEL: name: copy_odd_size_align16
; MIR: REP_MOVSW_16
; MIR: MOV8rm {{.*}} :: (load (s8) from %ir.src + 20, align 4)
; MIR: MOV8mr {{.*}} :: (store (s8) into %ir.dst + 20, align 4)
  call void @llvm.memcpy.p0.p0.i16(ptr align 16 %dst, ptr align 16 %src,
                                  i16 21, i1 false)
  ret void
}

define void @copy_unaligned(ptr %dst, ptr %src) minsize {
; CHECK-LABEL: copy_unaligned:
; CHECK: cld
; CHECK: rep{{[; ]}}movsw
  call void @llvm.memcpy.p0.p0.i16(ptr align 1 %dst, ptr align 1 %src,
                                  i16 20, i1 false)
  ret void
}

; This is the shape emitted for local aggregate copies: although the memcpy
; intrinsic has generic pointers, its pointers trace back to stack allocas.
define void @copy_stack_alloca_cast() minsize {
; CHECK-LABEL: copy_stack_alloca_cast:
; CHECK: movw %es, %ax
; CHECK: movw %ds, %dx
; CHECK: pushw %ss
; CHECK: popw %es
; CHECK: pushw %ss
; CHECK: popw %ds
; CHECK: cld
; CHECK: rep{{[; ]}}movsw
; CHECK: movw %dx, %ds
; CHECK: movw %ax, %es
  %dst = alloca [10 x i16], align 2, addrspace(2)
  %src = alloca [10 x i16], align 2, addrspace(2)
  %dst.cast = addrspacecast ptr addrspace(2) %dst to ptr
  %src.cast = addrspacecast ptr addrspace(2) %src to ptr
  call void @llvm.memcpy.p0.p0.i16(ptr align 2 %dst.cast, ptr align 2 %src.cast,
                                  i16 20, i1 false)
  ret void
}

define void @copy_four_words(ptr %dst, ptr %src) minsize {
; CHECK-LABEL: copy_four_words:
; CHECK: cld
; CHECK: rep{{[; ]}}movsw
  call void @llvm.memcpy.p0.p0.i16(ptr align 2 %dst, ptr align 2 %src,
                                  i16 8, i1 false)
  ret void
}

define void @copy_10_bytes(ptr %dst, ptr %src) minsize {
; CHECK-LABEL: copy_10_bytes:
; CHECK: cld
; CHECK: rep{{[; ]}}movsw
  call void @llvm.memcpy.p0.p0.i16(ptr align 2 %dst, ptr align 2 %src,
                                  i16 10, i1 false)
  ret void
}

define void @copy_nine_words(ptr %dst, ptr %src) minsize {
; CHECK-LABEL: copy_nine_words:
; CHECK: cld
; CHECK: movw $9, %cx
; CHECK: rep{{[; ]}}movsw
  call void @llvm.memcpy.p0.p0.i16(ptr align 2 %dst, ptr align 2 %src,
                                  i16 18, i1 false)
  ret void
}

define void @copy_three_words(ptr %dst, ptr %src) minsize {
; CHECK-LABEL: copy_three_words:
; CHECK-NOT: rep{{[; ]}}movsw
  call void @llvm.memcpy.p0.p0.i16(ptr align 2 %dst, ptr align 2 %src,
                                  i16 6, i1 false)
  ret void
}

define void @copy_four_words_stack(ptr addrspace(2) %dst,
                                   ptr addrspace(2) %src) minsize {
; CHECK-LABEL: copy_four_words_stack:
; CHECK: movw %es, %ax
; CHECK: movw %ds, %dx
; CHECK: pushw %ss
; CHECK: popw %es
; CHECK: pushw %ss
; CHECK: popw %ds
; CHECK: cld
; CHECK: rep{{[; ]}}movsw
; CHECK: movw %dx, %ds
; CHECK: movw %ax, %es
  call void @llvm.memcpy.p2.p2.i16(ptr addrspace(2) align 2 %dst,
                                   ptr addrspace(2) align 2 %src,
                                   i16 8, i1 false)
  ret void
}

define void @copy_mixed_provenance(ptr %dst, ptr %src, i1 %choose_stack)
    minsize {
; CHECK-LABEL: copy_mixed_provenance:
; CHECK-NOT: rep{{[; ]}}movsw
; CHECK-NOT: call
; CHECK: movw
; CHECK: movw
; MIR-LABEL: name: copy_mixed_provenance
; MIR-NOT: REP_MOVSW_16
  %stack = alloca [10 x i16], align 2, addrspace(2)
  %stack.cast = addrspacecast ptr addrspace(2) %stack to ptr
  %src.choice = select i1 %choose_stack, ptr %stack.cast, ptr %src
  call void @llvm.memcpy.p0.p0.i16(ptr align 2 %dst, ptr align 2 %src.choice,
                                  i16 20, i1 false)
  ret void
}

; MIXED-LABEL: copy_mixed_provenance:
; MIXED-NOT: call
; MIXED-NOT: rep{{[; ]}}movsw
; MIXED-LABEL: copy_far:

define void @copy_far(ptr addrspace(3) %dst, ptr addrspace(3) %src) minsize {
; CHECK-LABEL: copy_far:
; CHECK-NOT: rep{{[; ]}}movsw
; MIR-LABEL: name: copy_far
; MIR-NOT: REP_MOVSW_16
  call void @llvm.memcpy.p3.p3.i16(ptr addrspace(3) align 2 %dst,
                                  ptr addrspace(3) align 2 %src,
                                  i16 20, i1 false)
  ret void
}

define void @copy_volatile(ptr %dst, ptr %src) minsize {
; CHECK-LABEL: copy_volatile:
; CHECK-NOT: rep{{[; ]}}movsw
  call void @llvm.memcpy.p0.p0.i16(ptr align 2 %dst, ptr align 2 %src,
                                  i16 20, i1 true)
  ret void
}

define void @copy_may_overlap(ptr %dst, ptr %src) minsize {
; CHECK-LABEL: copy_may_overlap:
; CHECK-NOT: rep{{[; ]}}movsw
  call void @llvm.memmove.p0.p0.i16(ptr align 2 %dst, ptr align 2 %src,
                                   i16 20, i1 false)
  ret void
}
