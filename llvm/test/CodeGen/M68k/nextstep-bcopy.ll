; RUN: llc -mtriple=m68k-apple-nextstep3.1 -mcpu=M68040 -O0 -disable-tail-calls < %s | FileCheck %s --check-prefix=NEXT
; RUN: llc -mtriple=m68k-unknown-linux-gnu -mcpu=M68040 -O0 -disable-tail-calls < %s | FileCheck %s --check-prefix=ELF

@destination = global [64 x i8] zeroinitializer, align 2
@source = global [64 x i8] zeroinitializer, align 2

define void @implicit_copy() {
entry:
  call void @llvm.memcpy.p0.p0.i32(ptr align 2 @destination,
                                   ptr align 2 @source, i32 64, i1 false)
  ret void
}

; The NeXT implicit-copy fallback follows the historical bcopy(src, dst, n)
; contract. The stack argument slots make the operand order observable.
; NEXT-LABEL: _implicit_copy:
; NEXT: move.l %sp, [[BASE:%a[0-7]]]
; NEXT-DAG: move.l #_source, ([[BASE]])
; NEXT-DAG: move.l #_destination, (4,[[BASE]])
; NEXT-DAG: move.l #64, (8,[[BASE]])
; NEXT: jsr _bcopy
; ELF-LABEL: implicit_copy:
; ELF: jsr memcpy
; ELF-NOT: jsr bcopy

define void @volatile_copy_36() {
entry:
  call void @llvm.memcpy.p0.p0.i32(ptr align 2 @destination,
                                   ptr align 2 @source, i32 36, i1 true)
  ret void
}

; Generic lowering allows a volatile memcpy libcall when it is not forced
; inline. NeXT's implicit fallback uses the historical bcopy argument order.
; NEXT-LABEL: _volatile_copy_36:
; NEXT: move.l %sp, [[BASE36:%a[0-7]]]
; NEXT-DAG: move.l #_source, ([[BASE36]])
; NEXT-DAG: move.l #_destination, (4,[[BASE36]])
; NEXT-DAG: move.l #36, (8,[[BASE36]])
; NEXT: jsr _bcopy
; ELF-LABEL: volatile_copy_36:
; ELF: jsr memcpy
; ELF-NOT: jsr bcopy

define void @volatile_copy_62() {
entry:
  call void @llvm.memcpy.p0.p0.i32(ptr align 2 @destination,
                                   ptr align 2 @source, i32 62, i1 true)
  ret void
}

; NEXT-LABEL: _volatile_copy_62:
; NEXT: move.l %sp, [[BASE62:%a[0-7]]]
; NEXT-DAG: move.l #_source, ([[BASE62]])
; NEXT-DAG: move.l #_destination, (4,[[BASE62]])
; NEXT-DAG: move.l #62, (8,[[BASE62]])
; NEXT: jsr _bcopy
; ELF-LABEL: volatile_copy_62:
; ELF: jsr memcpy
; ELF-NOT: jsr bcopy

define void @inline_copy() {
entry:
  call void @llvm.memcpy.inline.p0.p0.i32(ptr align 2 @destination,
                                          ptr align 2 @source, i32 64,
                                          i1 false)
  ret void
}

; The forced-inline intrinsic cannot become a helper call.
; NEXT-LABEL: _inline_copy:
; NEXT-NOT: jsr _bcopy
; NEXT-NOT: jsr _memcpy

define void @volatile_inline_copy() {
entry:
  call void @llvm.memcpy.inline.p0.p0.i32(ptr align 2 @destination,
                                          ptr align 2 @source, i32 36,
                                          i1 true)
  ret void
}

; Even with volatile accesses, memcpy.inline must not be converted to a call.
; NEXT-LABEL: _volatile_inline_copy:
; NEXT-NOT: jsr _bcopy
; NEXT-NOT: jsr _memcpy
; ELF-LABEL: volatile_inline_copy:
; ELF-NOT: jsr bcopy
; ELF-NOT: jsr memcpy
; ELF-LABEL: explicit_memcpy:
; ELF: jsr memcpy

define void @explicit_memcpy(ptr %dst, ptr %src, i32 %size) {
entry:
  %unused = call ptr @memcpy(ptr %dst, ptr %src, i32 %size)
  ret void
}

; Direct calls to memcpy remain direct calls on NeXT.
; NEXT-LABEL: _explicit_memcpy:
; NEXT: jsr _memcpy

define void @overlapping_move(ptr %dst, ptr %src) {
entry:
  call void @llvm.memmove.p0.p0.i32(ptr align 2 %dst, ptr align 2 %src,
                                    i32 64, i1 false)
  ret void
}

; Memmove retains its overlap-safe helper.
; NEXT-LABEL: _overlapping_move:
; NEXT: jsr _memmove

declare ptr @memcpy(ptr, ptr, i32)
declare void @llvm.memcpy.p0.p0.i32(ptr nocapture writeonly, ptr nocapture readonly, i32, i1 immarg)
declare void @llvm.memcpy.inline.p0.p0.i32(ptr nocapture writeonly, ptr nocapture readonly, i32, i1 immarg)
declare void @llvm.memmove.p0.p0.i32(ptr nocapture writeonly, ptr nocapture readonly, i32, i1 immarg)
