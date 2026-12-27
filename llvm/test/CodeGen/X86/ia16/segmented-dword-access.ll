; RUN: llc -mtriple=ia16-pc-msdos -target-abi=medium -mcpu=i386 -O0 -verify-machineinstrs < %s | FileCheck %s --check-prefix=I386
; RUN: llc -mtriple=ia16-pc-msdos -target-abi=medium -mcpu=8086 -O0 -verify-machineinstrs < %s | FileCheck %s --check-prefix=I8086
; RUN: llc -mtriple=ia16-pc-msdos -target-abi=medium -mcpu=i386 -O2 -verify-machineinstrs < %s | FileCheck %s --check-prefix=I386
; RUN: llc -mtriple=ia16-pc-msdos -target-abi=medium -mcpu=8086 -O2 -verify-machineinstrs < %s | FileCheck %s --check-prefix=I8086

target datalayout = "e-m:e-A2-p:16:16-p1:32:16-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16-p7:16:16-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-n8:16-S16"
target triple = "ia16-pc-msdos"

; Volatile SS accesses retain the established word-access behavior.
define i32 @ss_aligned_volatile(ptr addrspace(2) %p) {
; I386-LABEL: ss_aligned_volatile:
; I386-NOT: movl %ss:
; I386-COUNT-2: mov{{(w|zwl)}} %ss:
; I8086-LABEL: ss_aligned_volatile:
; I8086-NOT: movl %ss:
; I8086: movw %ss:
  %v = load volatile i32, ptr addrspace(2) %p, align 4
  ret i32 %v
}

; Unbounded word-aligned SS offsets may wrap from fffe to zero and must remain
; two ordered word accesses on both CPU floors.
define void @ss_wrapping_volatile(ptr addrspace(2) %p, i32 %v) {
; I386-LABEL: ss_wrapping_volatile:
; I386-NOT: movl %ss:
; I386-COUNT-2: movw {{.*}}%ss:
; I8086-LABEL: ss_wrapping_volatile:
; I8086-NOT: movl %ss:
; I8086-COUNT-2: movw {{.*}}%ss:
  store volatile i32 %v, ptr addrspace(2) %p, align 2
  ret void
}

; A near pointer cast from a stack allocation retains its actual SS provenance,
; even when the access has a nonwrapping-object marker. The marker does not
; change the segment used for an address.
define i32 @stack_cast_load() {
; I386-LABEL: stack_cast_load:
; I386-NOT: movl %ds:
; I386-COUNT-2: movw
; I8086-LABEL: stack_cast_load:
; I8086-NOT: movl %ds:
; I8086-COUNT-2: movw
  %local = alloca i32, align 4, addrspace(2)
  %near = addrspacecast ptr addrspace(2) %local to ptr
  %value = load i32, ptr %near, align 4, !ia16.nonwrapping-object !0
  ret i32 %value
}

define void @ss_aligned_store_volatile(ptr addrspace(2) %p, i32 %v) {
; I386-LABEL: ss_aligned_store_volatile:
; I386-NOT: movl {{.*}}, %ss:
; I386-COUNT-2: movw {{.*}}, %ss:
; I8086-LABEL: ss_aligned_store_volatile:
; I8086-NOT: movl {{.*}}, %ss:
; I8086-COUNT-2: movw {{.*}}, %ss:
  store volatile i32 %v, ptr addrspace(2) %p, align 4
  ret void
}

; Small/medium-model default data pointers are 16-bit DS offsets. Four-byte
; alignment rules out a dword crossing ffff, allowing one native access. The
; lowering carries an explicit DS operand for BP-based addresses; the printer
; omits a redundant DS override when it picks a BX/SI/DI address instead.
define i32 @near_data_load_aligned(ptr %p) {
; I386-LABEL: near_data_load_aligned:
; I386: addl
; I8086-LABEL: near_data_load_aligned:
; I8086-NOT: movl
; I8086-COUNT-2: movw
  %v = load i32, ptr %p, align 4
  %r = add i32 %v, 7
  ret i32 %r
}

define void @near_data_store_aligned(ptr %p, i32 %v) {
; I386-LABEL: near_data_store_aligned:
; I386: movl
; I8086-LABEL: near_data_store_aligned:
; I8086-NOT: movl
; I8086-COUNT-2: movw
  store i32 %v, ptr %p, align 4
  ret void
}

define i64 @near_data_i64_load_aligned(ptr %p) {
; I386-LABEL: near_data_i64_load_aligned:
; I386-COUNT-2: movl
; I8086-LABEL: near_data_i64_load_aligned:
; I8086-NOT: movl
; I8086-COUNT-4: movw
  %v = load i64, ptr %p, align 4
  ret i64 %v
}

define void @near_data_i64_store_aligned(ptr %p, i64 %v) {
; I386-LABEL: near_data_i64_store_aligned:
; I386-COUNT-2: movl
; I8086-LABEL: near_data_i64_store_aligned:
; I8086-NOT: movl
; I8086-COUNT-4: movw
  store i64 %v, ptr %p, align 4
  ret void
}

; A word-aligned near DS dword could start at fffe and wrap halfway through;
; keep the accesses ordered as words even on a 386.
define i32 @near_data_load_unaligned(ptr %p) {
; I386-LABEL: near_data_load_unaligned:
; I386-NOT: movl
; I386-COUNT-2: movw
  %v = load i32, ptr %p, align 2
  ret i32 %v
}

define void @near_data_store_unaligned(ptr %p, i32 %v) {
; I386-LABEL: near_data_store_unaligned:
; I386-NOT: movl {{.*}},
; I386-COUNT-2: movw {{.*}},
; I8086-LABEL: near_data_store_unaligned:
; I8086-NOT: movl {{.*}},
; I8086-COUNT-2: movw {{.*}},
  store i32 %v, ptr %p, align 2
  ret void
}

; A four-byte aligned far offset cannot wrap within its segment. The 386 path
; can issue one ES-qualified dword access, while an 8086 keeps word accesses.
define i32 @far_load_aligned(ptr addrspace(3) %p) {
; I386-LABEL: far_load_aligned:
; I386: movl %es:
; I8086-LABEL: far_load_aligned:
; I8086-NOT: movl %es:
; I8086-COUNT-2: movw %es:
  %v = load i32, ptr addrspace(3) %p, align 4
  %r = add i32 %v, 7
  ret i32 %r
}

define void @far_store_aligned(ptr addrspace(3) %p, i32 %v) {
; I386-LABEL: far_store_aligned:
; I386: movl {{.*}}, %es:
; I8086-LABEL: far_store_aligned:
; I8086-NOT: movl {{.*}}, %es:
; I8086-COUNT-2: movw {{.*}}, %es:
  store i32 %v, ptr addrspace(3) %p, align 4
  ret void
}

define i32 @far_load_unaligned(ptr addrspace(3) %p) {
; I386-LABEL: far_load_unaligned:
; I386-NOT: movl %es:
; I386-COUNT-2: movw %es:
; I8086-LABEL: far_load_unaligned:
; I8086-NOT: movl %es:
; I8086-COUNT-2: movw %es:
  %v = load i32, ptr addrspace(3) %p, align 2
  ret i32 %v
}

define void @far_store_unaligned(ptr addrspace(3) %p, i32 %v) {
; I386-LABEL: far_store_unaligned:
; I386-NOT: movl {{.*}}, %es:
; I386-COUNT-2: movw {{.*}}, %es:
; I8086-LABEL: far_store_unaligned:
; I8086-NOT: movl {{.*}}, %es:
; I8086-COUNT-2: movw {{.*}}, %es:
  store i32 %v, ptr addrspace(3) %p, align 2
  ret void
}

; A far dword access may start at fffc and a later dword in the same 64-bit
; access must wrap its offset to zero without advancing the selector.
define i64 @far_i64_load_aligned(ptr addrspace(3) %p) {
; I386-LABEL: far_i64_load_aligned:
; I386-COUNT-2: movl %es:
; I8086-LABEL: far_i64_load_aligned:
; I8086-NOT: movl %es:
; I8086-COUNT-4: movw %es:
  %v = load i64, ptr addrspace(3) %p, align 4
  ret i64 %v
}

define void @far_i64_store_aligned(ptr addrspace(3) %p, i64 %v) {
; I386-LABEL: far_i64_store_aligned:
; I386-COUNT-2: movl {{.*}}, %es:
; I8086-LABEL: far_i64_store_aligned:
; I8086-NOT: movl {{.*}}, %es:
; I8086-COUNT-4: movw {{.*}}, %es:
  store i64 %v, ptr addrspace(3) %p, align 4
  ret void
}

; Far code uses the same packed offset-wrap representation as far data.
define i32 @far_code_load_aligned(ptr addrspace(6) %p) {
; I386-LABEL: far_code_load_aligned:
; I386: movl %es:
; I8086-LABEL: far_code_load_aligned:
; I8086-NOT: movl %es:
; I8086-COUNT-2: movw %es:
  %v = load i32, ptr addrspace(6) %p, align 4
  ret i32 %v
}

define i64 @far_code_i64_load_aligned(ptr addrspace(6) %p) {
; I386-LABEL: far_code_i64_load_aligned:
; I386-NOT: movw %es:
; I386-COUNT-2: movl %es:
; I386-NOT: movw %es:
; I8086-LABEL: far_code_i64_load_aligned:
; I8086-NOT: movl %es:
; I8086-COUNT-4: movw %es:
  %v = load i64, ptr addrspace(6) %p, align 4
  ret i64 %v
}

define void @far_code_i64_store_aligned(ptr addrspace(6) %p, i64 %v) {
; I386-LABEL: far_code_i64_store_aligned:
; I386-NOT: movw {{.*}}, %es:
; I386-COUNT-2: movl {{.*}}, %es:
; I386-NOT: movw {{.*}}, %es:
; I8086-LABEL: far_code_i64_store_aligned:
; I8086-NOT: movl {{.*}}, %es:
; I8086-COUNT-4: movw {{.*}}, %es:
  store i64 %v, ptr addrspace(6) %p, align 4
  ret void
}

; The model-dependent program pointer is packed far in a medium-code layout.
define i32 @model_code_load_aligned(ptr addrspace(1) %p) {
; I386-LABEL: model_code_load_aligned:
; I386: movl %es:
; I8086-LABEL: model_code_load_aligned:
; I8086-NOT: movl %es:
; I8086-COUNT-2: movw %es:
  %v = load i32, ptr addrspace(1) %p, align 4
  ret i32 %v
}

define i64 @model_code_i64_load_aligned(ptr addrspace(1) %p) {
; I386-LABEL: model_code_i64_load_aligned:
; I386-NOT: movw %es:
; I386-COUNT-2: movl %es:
; I386-NOT: movw %es:
; I8086-LABEL: model_code_i64_load_aligned:
; I8086-NOT: movl %es:
; I8086-COUNT-4: movw %es:
  %v = load i64, ptr addrspace(1) %p, align 4
  ret i64 %v
}

define void @model_code_i64_store_aligned(ptr addrspace(1) %p, i64 %v) {
; I386-LABEL: model_code_i64_store_aligned:
; I386-NOT: movw {{.*}}, %es:
; I386-COUNT-2: movl {{.*}}, %es:
; I386-NOT: movw {{.*}}, %es:
; I8086-LABEL: model_code_i64_store_aligned:
; I8086-NOT: movl {{.*}}, %es:
; I8086-COUNT-4: movw {{.*}}, %es:
  store i64 %v, ptr addrspace(1) %p, align 4
  ret void
}

; A dynamic huge pointer cannot prove that the access stays below its 20-bit
; wrap boundary, so it keeps ordered words even on a 386.
define i32 @huge_load_aligned(ptr addrspace(4) %p) {
; I386-LABEL: huge_load_aligned:
; I386-NOT: movl %es:
; I386-COUNT-2: movw %es:
; I8086-LABEL: huge_load_aligned:
; I8086-NOT: movl %es:
; I8086-COUNT-2: movw %es:
  %v = load i32, ptr addrspace(4) %p, align 4
  %r = add i32 %v, 7
  ret i32 %r
}

; When both selector and offset are known not to cross the 20-bit boundary,
; huge-pointer access can use the same native dword operation.
define i32 @huge_constant_load() {
; I386-LABEL: huge_constant_load:
; I386: movl %es:
; I8086-LABEL: huge_constant_load:
; I8086-NOT: movl %es:
; I8086: movw %es:
  %p = inttoptr i32 74560 to ptr addrspace(4)
  %v = load i32, ptr addrspace(4) %p, align 4
  ret i32 %v
}

; An i64 at linear ffffc has one dword ending at the one-megabyte boundary
; and a second dword beginning at linear zero. The 386 path must normalize the
; second selector rather than allowing its access to cross the boundary.
define i64 @huge_i64_wrap_constant_load() {
; I386-LABEL: huge_i64_wrap_constant_load:
; I386: movw $12, %bx
; I386: movw $-1, %ax
; I386: movw %ax, %es
; I386: movl %es:(%bx)
; I386: xorw %bx, %bx
; I386: movw %bx, %es
; I386: movl %es:(%bx)
; I8086-LABEL: huge_i64_wrap_constant_load:
; I8086-NOT: movl %es:
; I8086-COUNT-4: movw %es:
  %p = inttoptr i32 1048572 to ptr addrspace(4)
  %v = load i64, ptr addrspace(4) %p, align 4
  ret i64 %v
}

define void @huge_i64_wrap_constant_store(i64 %v) {
; I386-LABEL: huge_i64_wrap_constant_store:
; I386: movw $12, %bx
; I386: movw $-1, %[[SEG:[a-z]+]]
; I386: movw %[[SEG]], %es
; I386: movl {{.*}}, %es:(%bx)
; I386: xorw %bx, %bx
; I386: movw %bx, %es
; I386: movl {{.*}}, %es:(%bx)
; I8086-LABEL: huge_i64_wrap_constant_store:
; I8086-NOT: movl {{.*}}, %es:
; I8086-COUNT-4: movw {{.*}}, %es:
  %p = inttoptr i32 1048572 to ptr addrspace(4)
  store i64 %v, ptr addrspace(4) %p, align 4
  ret void
}

; A dynamic 64-bit access also retains four words unless each dword chunk can
; prove it does not cross the huge address-space wrap boundary.
define i64 @huge_i64_load_aligned(ptr addrspace(4) %p) {
; I386-LABEL: huge_i64_load_aligned:
; I386-NOT: movl %es:
; I386-COUNT-4: movw %es:
; I8086-LABEL: huge_i64_load_aligned:
; I8086-NOT: movl %es:
; I8086-COUNT-4: movw %es:
  %v = load i64, ptr addrspace(4) %p, align 4
  ret i64 %v
}

; A CS-relative offset has the same 64KB wrap boundary as SS and far data.
define i32 @cs_load_aligned(ptr addrspace(7) %p) {
; I386-LABEL: cs_load_aligned:
; I386: movl %cs:
; I8086-LABEL: cs_load_aligned:
; I8086-NOT: movl %cs:
; I8086: movw %cs:
  %v = load i32, ptr addrspace(7) %p, align 4
  %r = add i32 %v, 7
  ret i32 %r
}

define i64 @cs_i64_load_aligned(ptr addrspace(7) %p) {
; I386-LABEL: cs_i64_load_aligned:
; I386-NOT: movw %cs:
; I386-COUNT-2: movl %cs:
; I386-NOT: movw %cs:
; I8086-LABEL: cs_i64_load_aligned:
; I8086-NOT: movl %cs:
; I8086-COUNT-4: movw %cs:
  %v = load i64, ptr addrspace(7) %p, align 4
  ret i64 %v
}

define void @cs_i64_store_aligned(ptr addrspace(7) %p, i64 %v) {
; I386-LABEL: cs_i64_store_aligned:
; I386-NOT: movw {{.*}}, %cs:
; I386-COUNT-2: movl {{.*}}, %cs:
; I386-NOT: movw {{.*}}, %cs:
; I8086-LABEL: cs_i64_store_aligned:
; I8086-NOT: movl {{.*}}, %cs:
; I8086-COUNT-4: movw {{.*}}, %cs:
  store i64 %v, ptr addrspace(7) %p, align 4
  ret void
}

define i64 @ss_i64_load_aligned(ptr addrspace(2) %p) {
; I386-LABEL: ss_i64_load_aligned:
; I386-NOT: movw %ss:
; I386-COUNT-2: movl %ss:
; I386-NOT: movw %ss:
; I8086-LABEL: ss_i64_load_aligned:
; I8086-NOT: movl %ss:
; I8086-COUNT-4: movw %ss:
  %v = load i64, ptr addrspace(2) %p, align 4
  ret i64 %v
}

define void @ss_i64_store_aligned(ptr addrspace(2) %p, i64 %v) {
; I386-LABEL: ss_i64_store_aligned:
; I386-COUNT-2: movl {{.*}}, %ss:
; I8086-LABEL: ss_i64_store_aligned:
; I8086-NOT: movl {{.*}}, %ss:
; I8086-COUNT-4: movw {{.*}}, %ss:
  store i64 %v, ptr addrspace(2) %p, align 4
  ret void
}

; An offset that cannot be proven safe for a huge access keeps the legacy
; word sequence on both CPU floors, even for stores.
define void @huge_store_aligned(ptr addrspace(4) %p, i32 %v) {
; I386-LABEL: huge_store_aligned:
; I386-NOT: movl {{.*}}, %es:
; I386-COUNT-2: movw {{.*}}, %es:
; I8086-LABEL: huge_store_aligned:
; I8086-NOT: movl {{.*}}, %es:
; I8086-COUNT-2: movw {{.*}}, %es:
  store i32 %v, ptr addrspace(4) %p, align 4
  ret void
}

; Near CS-relative storage uses a 16-bit offset in the current code bank.
define void @cs_store_aligned(ptr addrspace(7) %p, i32 %v) {
; I386-LABEL: cs_store_aligned:
; I386: movl {{.*}}, %cs:
; I8086-LABEL: cs_store_aligned:
; I8086-NOT: movl {{.*}}, %cs:
; I8086-COUNT-2: movw {{.*}}, %cs:
  store i32 %v, ptr addrspace(7) %p, align 4
  ret void
}

define i32 @cs_load_unaligned(ptr addrspace(7) %p) {
; I386-LABEL: cs_load_unaligned:
; I386-NOT: movl %cs:
; I386-COUNT-2: movw %cs:
; I8086-LABEL: cs_load_unaligned:
; I8086-NOT: movl %cs:
; I8086-COUNT-2: movw %cs:
  %v = load i32, ptr addrspace(7) %p, align 2
  ret i32 %v
}

!0 = !{i32 4}
