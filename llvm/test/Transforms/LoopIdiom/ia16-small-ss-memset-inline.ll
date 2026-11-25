; RUN: opt -passes='loop(loop-idiom)' -S %s | FileCheck %s --check-prefix=IDIOM
; RUN: opt -passes='loop(loop-idiom)' -S %s | opt -passes='cgscc(function-attrs)' -S | opt -passes='dse' -S | FileCheck %s --check-prefix=DSE
; RUN: opt -passes='default<O2>' -S %s | FileCheck %s --check-prefix=DEFAULT
; RUN: opt -passes='loop(loop-idiom)' -S %s | llc -mtriple=ia16-pc-msdos -mcpu=8086 -verify-machineinstrs -filetype=asm | FileCheck %s --check-prefix=ASM

target datalayout = "e-m:e-P1-p:16:16-p1:16:16-p2:16:16-p3:16:16-p4:32:16-p5:16:16-p6:32:16-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-A2-n8:16-S16"
target triple = "ia16-pc-msdos"

declare void @llvm.memset.p0.i16(ptr, i8, i16, i1 immarg)
declare void @consume(ptr addrspace(2))
declare void @opaque_read(ptr addrspace(2))

define internal void @write16(ptr addrspace(2) writeonly captures(none) %p,
                              i8 %v) minsize optsize "no-builtins" {
entry:
  br label %loop

loop:
  %i = phi i16 [ 0, %entry ], [ %inc, %body ]
  %done = icmp eq i16 %i, 16
  br i1 %done, label %exit, label %body

body:
  %q = getelementptr inbounds nuw i8, ptr addrspace(2) %p, i16 %i
  store i8 %v, ptr addrspace(2) %q, align 1
  %inc = add nuw nsw i16 %i, 1
  br label %loop

exit:
  ret void
}

define internal void @write20(ptr addrspace(2) writeonly captures(none) %p,
                              i8 %v) minsize optsize "no-builtins" {
entry:
  br label %loop

loop:
  %i = phi i16 [ 0, %entry ], [ %inc, %body ]
  %done = icmp eq i16 %i, 20
  br i1 %done, label %exit, label %body

body:
  %q = getelementptr inbounds nuw i8, ptr addrspace(2) %p, i16 %i
  store i8 %v, ptr addrspace(2) %q, align 1
  %inc = add nuw nsw i16 %i, 1
  br label %loop

exit:
  ret void
}

define internal void @write16_forceinline(
    ptr addrspace(2) writeonly captures(none) %p, i8 %v)
    alwaysinline minsize optsize "no-builtins" {
entry:
  br label %loop

loop:
  %i = phi i16 [ 0, %entry ], [ %inc, %body ]
  %done = icmp eq i16 %i, 16
  br i1 %done, label %exit, label %body

body:
  %q = getelementptr inbounds nuw i8, ptr addrspace(2) %p, i16 %i
  store i8 %v, ptr addrspace(2) %q, align 1
  %inc = add nuw nsw i16 %i, 1
  br label %loop

exit:
  ret void
}

define internal void @write8(ptr addrspace(2) writeonly captures(none) %p,
                             i8 %v) minsize optsize "no-builtins" {
entry:
  br label %loop

loop:
  %i = phi i16 [ 0, %entry ], [ %inc, %body ]
  %done = icmp eq i16 %i, 8
  br i1 %done, label %exit, label %body

body:
  %q = getelementptr inbounds nuw i8, ptr addrspace(2) %p, i16 %i
  store i8 %v, ptr addrspace(2) %q, align 1
  %inc = add nuw nsw i16 %i, 1
  br label %loop

exit:
  ret void
}

define internal void @write16_descending(
    ptr addrspace(2) writeonly captures(none) %p, i8 %v)
    minsize optsize "no-builtins" {
entry:
  br label %loop

loop:
  %i = phi i16 [ 15, %entry ], [ %dec, %body ]
  %done = icmp eq i16 %i, -1
  br i1 %done, label %exit, label %body

body:
  %q = getelementptr inbounds i8, ptr addrspace(2) %p, i16 %i
  store i8 %v, ptr addrspace(2) %q, align 1
  %dec = sub nsw i16 %i, 1
  br label %loop

exit:
  ret void
}

define internal void @write_dynamic(ptr addrspace(2) writeonly captures(none) %p,
                                    i8 %v, i16 %count)
    minsize optsize "no-builtins" {
entry:
  br label %loop

loop:
  %i = phi i16 [ 0, %entry ], [ %inc, %body ]
  %done = icmp eq i16 %i, %count
  br i1 %done, label %exit, label %body

body:
  %q = getelementptr inbounds nuw i8, ptr addrspace(2) %p, i16 %i
  store i8 %v, ptr addrspace(2) %q, align 1
  %inc = add nuw i16 %i, 1
  br label %loop

exit:
  ret void
}

define internal void @write_zero_trip(ptr addrspace(2) writeonly captures(none) %p,
                                      i8 %v) minsize optsize "no-builtins" {
entry:
  br label %loop

loop:
  %i = phi i16 [ 0, %entry ], [ %inc, %body ]
  %done = icmp eq i16 %i, 0
  br i1 %done, label %exit, label %body

body:
  %q = getelementptr inbounds nuw i8, ptr addrspace(2) %p, i16 %i
  store i8 %v, ptr addrspace(2) %q, align 1
  %inc = add nuw nsw i16 %i, 1
  br label %loop

exit:
  ret void
}

define void @outlined_initialized(i8 %v) minsize optsize "no-builtins" {
entry:
  %x = alloca [16 x i8], align 1, addrspace(2)
  %x.ascast = addrspacecast ptr addrspace(2) %x to ptr
  call void @llvm.memset.p0.i16(ptr %x.ascast, i8 0, i16 16, i1 false)
  call void @write16(ptr addrspace(2) %x, i8 %v)
  call void @consume(ptr addrspace(2) %x)
  ret void
}

define void @forced_inline_initialized(i8 %v) minsize optsize "no-builtins" {
entry:
  %x = alloca [16 x i8], align 1, addrspace(2)
  %x.ascast = addrspacecast ptr addrspace(2) %x to ptr
  call void @llvm.memset.p0.i16(ptr %x.ascast, i8 0, i16 16, i1 false)
  br label %loop

loop:
  %i = phi i16 [ 0, %entry ], [ %inc, %body ]
  %done = icmp eq i16 %i, 16
  br i1 %done, label %exit, label %body

body:
  %q = getelementptr inbounds nuw i8, ptr addrspace(2) %x, i16 %i
  store i8 %v, ptr addrspace(2) %q, align 1
  %inc = add nuw nsw i16 %i, 1
  br label %loop

exit:
  call void @consume(ptr addrspace(2) %x)
  ret void
}

define void @forced_inline_call_initialized(i8 %v)
    minsize optsize "no-builtins" {
entry:
  %x = alloca [16 x i8], align 1, addrspace(2)
  %x.ascast = addrspacecast ptr addrspace(2) %x to ptr
  call void @llvm.memset.p0.i16(ptr %x.ascast, i8 0, i16 16, i1 false)
  call void @write16_forceinline(ptr addrspace(2) %x, i8 %v)
  call void @consume(ptr addrspace(2) %x)
  ret void
}

define void @partial_initialized(i8 %v) minsize optsize "no-builtins" {
entry:
  %x = alloca [16 x i8], align 1, addrspace(2)
  %x.ascast = addrspacecast ptr addrspace(2) %x to ptr
  call void @llvm.memset.p0.i16(ptr %x.ascast, i8 0, i16 16, i1 false)
  call void @write8(ptr addrspace(2) %x, i8 %v)
  call void @consume(ptr addrspace(2) %x)
  ret void
}

define void @descending_initialized(i8 %v) minsize optsize "no-builtins" {
entry:
  %x = alloca [16 x i8], align 1, addrspace(2)
  %x.ascast = addrspacecast ptr addrspace(2) %x to ptr
  call void @llvm.memset.p0.i16(ptr %x.ascast, i8 0, i16 16, i1 false)
  call void @write16_descending(ptr addrspace(2) %x, i8 %v)
  call void @consume(ptr addrspace(2) %x)
  ret void
}

define void @opaque_read_before_write(i8 %v) minsize optsize "no-builtins" {
entry:
  %x = alloca [16 x i8], align 1, addrspace(2)
  %x.ascast = addrspacecast ptr addrspace(2) %x to ptr
  call void @llvm.memset.p0.i16(ptr %x.ascast, i8 0, i16 16, i1 false)
  call void @opaque_read(ptr addrspace(2) %x)
  call void @write16(ptr addrspace(2) %x, i8 %v)
  call void @consume(ptr addrspace(2) %x)
  ret void
}

define void @opaque_consumer(i8 %v) minsize optsize "no-builtins" {
entry:
  %x = alloca [16 x i8], align 1, addrspace(2)
  %x.ascast = addrspacecast ptr addrspace(2) %x to ptr
  call void @llvm.memset.p0.i16(ptr %x.ascast, i8 0, i16 16, i1 false)
  call void @consume(ptr addrspace(2) %x)
  call void @write16(ptr addrspace(2) %x, i8 %v)
  ret void
}

define void @dynamic_initialized(i8 %v, i16 %count)
    minsize optsize "no-builtins" {
entry:
  %x = alloca [16 x i8], align 1, addrspace(2)
  %x.ascast = addrspacecast ptr addrspace(2) %x to ptr
  call void @llvm.memset.p0.i16(ptr %x.ascast, i8 0, i16 16, i1 false)
  call void @write_dynamic(ptr addrspace(2) %x, i8 %v, i16 %count)
  call void @consume(ptr addrspace(2) %x)
  ret void
}

define void @zero_trip_initialized(i8 %v) minsize optsize "no-builtins" {
entry:
  %x = alloca [16 x i8], align 1, addrspace(2)
  %x.ascast = addrspacecast ptr addrspace(2) %x to ptr
  call void @llvm.memset.p0.i16(ptr %x.ascast, i8 0, i16 16, i1 false)
  call void @write_zero_trip(ptr addrspace(2) %x, i8 %v)
  call void @consume(ptr addrspace(2) %x)
  ret void
}

; IDIOM-LABEL: define internal void @write16(
; IDIOM: call {{.*}}@llvm.memset.inline.p2.i16(ptr addrspace(2){{.*}}, i8 %v, i16 16, i1 false)
; IDIOM-NOT: store i8 %v, ptr addrspace(2)
; IDIOM-LABEL: define internal void @write20(
; IDIOM: call {{.*}}@llvm.memset.inline.p2.i16(ptr addrspace(2){{.*}}, i8 %v, i16 20, i1 false)
; IDIOM-NOT: store i8 %v, ptr addrspace(2)
; IDIOM-LABEL: define internal void @write8(
; IDIOM: call {{.*}}@llvm.memset.inline.p2.i16(ptr addrspace(2){{.*}}, i8 %v, i16 8, i1 false)
; IDIOM-NOT: store i8 %v, ptr addrspace(2)
; IDIOM-LABEL: define internal void @write16_descending(
; IDIOM-NOT: @llvm.memset.inline
; IDIOM: store i8 %v, ptr addrspace(2)
; IDIOM-LABEL: define internal void @write_dynamic(
; IDIOM-NOT: @llvm.memset.inline
; IDIOM: store i8 %v, ptr addrspace(2)
; IDIOM-LABEL: define internal void @write_zero_trip(
; IDIOM-NOT: @llvm.memset.inline
; IDIOM: store i8 %v, ptr addrspace(2)

; The initialized bytes are only dead after the full 16-byte overwrite.
; DSE-LABEL: define void @outlined_initialized(
; DSE-NOT: @llvm.memset.p0.i16
; DSE: call {{.*}}@write16
; DSE: call {{.*}}@consume
; DSE-LABEL: define void @forced_inline_initialized(
; DSE-NOT: @llvm.memset.p0.i16
; DSE: call {{.*}}@llvm.memset.inline.p2.i16
; DSE: call {{.*}}@consume
; DSE-LABEL: define void @forced_inline_call_initialized(
; DSE-NOT: @llvm.memset.p0.i16
; DSE: call {{.*}}@write16_forceinline
; DSE: call {{.*}}@consume
; DSE-LABEL: define void @partial_initialized(
; DSE: call {{.*}}@llvm.memset.p0.i16(ptr align 1 %{{.*}}, i8 0, i16 8, i1 false)
; DSE: call {{.*}}@write8
; DSE: call {{.*}}@consume
; DSE-LABEL: define void @descending_initialized(
; DSE: @llvm.memset.p0.i16
; DSE: call {{.*}}@write16_descending
; DSE: call {{.*}}@consume
; DSE-LABEL: define void @opaque_read_before_write(
; DSE: @llvm.memset.p0.i16
; DSE: call {{.*}}@opaque_read
; DSE: call {{.*}}@write16
; DSE-LABEL: define void @opaque_consumer(
; DSE: @llvm.memset.p0.i16
; DSE: call {{.*}}@consume
; DSE: call {{.*}}@write16
; DSE-LABEL: define void @dynamic_initialized(
; DSE: @llvm.memset.p0.i16
; DSE: call {{.*}}@write_dynamic
; DSE-LABEL: define void @zero_trip_initialized(
; DSE: @llvm.memset.p0.i16
; DSE: call {{.*}}@write_zero_trip

; The normal minsize pipeline still removes initialization for both outlined
; and inlined complete overwrites.
; DEFAULT-LABEL: define void @outlined_initialized(
; DEFAULT-NOT: @llvm.memset.p0.i16
; DEFAULT: @consume
; DEFAULT-LABEL: define void @forced_inline_initialized(
; DEFAULT-NOT: @llvm.memset.p0.i16
; DEFAULT: @consume
; DEFAULT-LABEL: define void @forced_inline_call_initialized(
; DEFAULT-NOT: @llvm.memset.p0.i16
; DEFAULT: @consume

; The inline AS2 fills use SS-relative string stores at the 8086 floor.
; ASM-LABEL: write16:
; ASM-NOT: callw memset
; ASM: cld
; ASM: rep;stosb
; ASM-LABEL: write20:
; ASM-NOT: callw memset
; ASM: cld
; ASM: rep;stosb
