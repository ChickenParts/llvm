; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -target-abi=compact -O0 -verify-machineinstrs %s -o - | FileCheck %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -target-abi=large -O0 -verify-machineinstrs %s -o - | FileCheck %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -target-abi=small -O0 -verify-machineinstrs -filetype=obj %s -o /dev/null
; RUN: llc -mtriple=ia16-none-elf -mcpu=80386 -target-abi=small -O0 -verify-machineinstrs -filetype=obj %s -o /dev/null
; RUN: llc -mtriple=ia16-none-elf -mcpu=80386 -target-abi=small -O0 -verify-machineinstrs %s -o - | FileCheck %s --check-prefix=NATIVE
;
; The IA-16 ABI guarantees only two-byte stack alignment. An eight-byte local
; cannot be addressed as an aligned offset from the incoming BP: callers may
; enter with any even SP. Keep BP-relative arguments/spills stable and align
; this allocation's own address before using alignment-derived OR offsets.
;
; This is the unoptimized IR emitted for an ordinary uint64_t identity
; function, including Clang's preferred alignment and stack-to-data cast.
define i64 @identity(i64 %value) addrspace(1) {
  %local = alloca i64, align 8, addrspace(2)
  %far = addrspacecast ptr addrspace(2) %local to ptr addrspace(3)
  store i64 %value, ptr addrspace(3) %far, align 8
  %result = load i64, ptr addrspace(3) %far, align 8
  ret i64 %result
}

; CHECK-LABEL: identity:
; CHECK: pushw %bp
; CHECK: movw %sp, %bp
; CHECK: andw $-8,
; CHECK: movw {{.*}}, %sp
; CHECK-NOT: (%sp)
; CHECK: popw %bp

; Native x87 argument types must also use IA-16's two-byte stack alignment;
; otherwise their fallback through the 32-bit calling convention requests an
; alignment which the IA-16 frame cannot provide.
define float @native_float_argument(i16 %tag, float %value) addrspace(1) {
  ret float %value
}

; NATIVE-LABEL: native_float_argument:
; NATIVE: flds 6(%bp)

define double @native_double_argument(i16 %tag, double %value) addrspace(1) {
  ret double %value
}

; NATIVE-LABEL: native_double_argument:
; NATIVE: fldl 6(%bp)

; Explicit alignment has the same contract as preferred scalar alignment.
define i16 @aligned_offset() addrspace(1) {
  %local = alloca [32 x i8], align 32, addrspace(2)
  call void @consume(ptr addrspace(2) %local)
  %offset = ptrtoint ptr addrspace(2) %local to i16
  ret i16 %offset
}

declare void @consume(ptr addrspace(2)) addrspace(1)

; CHECK-LABEL: aligned_offset:
; CHECK: andw $-32,
; CHECK: movw {{.*}}, %sp
; CHECK-NOT: (%sp)
; CHECK: popw %bp
