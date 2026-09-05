; RUN: llc -mtriple=ia16-none-elf -target-abi=small -o /dev/null %s
; RUN: llc -mtriple=ia16-none-elf -target-abi=compact -o /dev/null %s
; RUN: llc -mtriple=ia16-none-elf -target-abi=large -o /dev/null %s
;
; Keep the backend DataLayout aligned with Clang: a 32-bit segmented pointer
; occupies four bytes but has two-byte ABI alignment on IA-16.

target datalayout = "e-m:e-p:16:16-p1:16:16-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-n8:16-S16"
target triple = "ia16-none-elf"

@far_pointer_slot = addrspace(3) global ptr addrspace(3) null, align 2
@huge_pointer_slot = addrspace(4) global ptr addrspace(4) null, align 2
@far_code_pointer_slot = addrspace(6) global ptr addrspace(6) null, align 2

define i16 @probe() {
  ret i16 0
}
