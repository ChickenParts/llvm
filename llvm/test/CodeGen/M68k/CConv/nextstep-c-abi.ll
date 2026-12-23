; RUN: llc -mtriple=m68k-next-nextstep -O0 -disable-tail-calls -stop-after=finalize-isel < %s | FileCheck %s --check-prefix=NEXT
; RUN: llc -mtriple=m68k-unknown-linux-gnu -O0 -disable-tail-calls -stop-after=finalize-isel < %s | FileCheck %s --check-prefix=GENERIC
; RUN: llc -mtriple=m68k-next-nextstep -global-isel -stop-after=ir-translator < %s | FileCheck %s --check-prefix=GI-NEXT
; RUN: llc -mtriple=m68k-next-nextstep -O0 < %s | FileCheck %s --check-prefix=NEXT-STACK
; RUN: llc -mtriple=m68k-unknown-linux-gnu -O0 < %s | FileCheck %s --check-prefix=GENERIC-STACK

; NeXT's C ABI returns pointers in D0 for both definitions and calls. Generic
; M68k keeps its existing A0 pointer return convention.
define ptr @return_pointer(ptr %p) {
entry:
  ret ptr %p
}

declare ptr @sdk_pointer()

define ptr @call_pointer() {
entry:
  %p = call ptr @sdk_pointer()
  ret ptr %p
}

define fastcc ptr @return_fast_pointer(ptr %p) {
entry:
  ret ptr %p
}

define m68k_rtdcc ptr @return_rtd_pointer(ptr %p) {
entry:
  ret ptr %p
}

; NEXT-LABEL: name: return_pointer
; NEXT: $d0 = COPY
; NEXT: RET 0, $d0
; NEXT-LABEL: name: call_pointer
; NEXT: CALLb {{.*}}@sdk_pointer, csr_std{{.*}}implicit-def $d0
; NEXT: [[NEXT_PTR:%[0-9]+]]:xr32 = COPY $d0
; NEXT: $d0 = COPY [[NEXT_PTR]]
; NEXT: RET 0, $d0
; NEXT-LABEL: name: return_fast_pointer
; NEXT: $a0 = COPY
; NEXT: RET 0, $a0
; NEXT-LABEL: name: return_rtd_pointer
; NEXT: $a0 = COPY
; NEXT: RET 4, $a0

; GENERIC-LABEL: name: return_pointer
; GENERIC: $a0 = COPY
; GENERIC: RET 0, $a0
; GENERIC-LABEL: name: call_pointer
; GENERIC: CALLb {{.*}}@sdk_pointer, csr_std{{.*}}implicit-def $a0
; GENERIC: [[GENERIC_PTR:%[0-9]+]]:xr32 = COPY $a0
; GENERIC: $a0 = COPY [[GENERIC_PTR]]
; GENERIC: RET 0, $a0
; GENERIC-LABEL: name: return_fast_pointer
; GENERIC: $a0 = COPY
; GENERIC: RET 0, $a0
; GENERIC-LABEL: name: return_rtd_pointer
; GENERIC: $a0 = COPY
; GENERIC: RET 4, $a0

; GlobalISel must use the same target-specific convention for a callee and
; call result. Stop at IRTranslator because later M68k GlobalISel passes are
; not yet supported for a complete pointer-call pipeline.
; GI-NEXT-LABEL: name: return_pointer
; GI-NEXT: $d0 = COPY
; GI-NEXT: RTS implicit $d0
; GI-NEXT-LABEL: name: call_pointer
; GI-NEXT: CALLb @sdk_pointer, csr_std, implicit $sp, implicit-def $d0
; GI-NEXT: [[GI_PTR:%[0-9]+]]:_(p0) = COPY $d0
; GI-NEXT: $d0 = COPY [[GI_PTR]](p0)
; GI-NEXT: RTS implicit $d0

; Variadic arguments remain stack-passed in the three four-byte slots.
declare i32 @variadic_sum(i32, ...)

define i32 @call_variadic() {
entry:
  %r = call i32 (i32, ...) @variadic_sum(i32 1, i32 2, i32 3)
  %v = add i32 %r, 1
  ret i32 %v
}

; NEXT-LABEL: name: call_variadic
; NEXT: ADJCALLSTACKDOWN 12, 0
; NEXT: MOV32pi 8, {{.*}}, 3
; NEXT: MOV32pi 4, {{.*}}, 2
; NEXT: MOV32ji {{.*}}, 1
; NEXT: CALLb {{.*}}@variadic_sum, csr_std{{.*}}implicit-def $d0

; GENERIC-LABEL: name: call_variadic
; GENERIC: ADJCALLSTACKDOWN 12, 0
; GENERIC: MOV32pi 8, {{.*}}, 3
; GENERIC: MOV32pi 4, {{.*}}, 2
; GENERIC: MOV32ji {{.*}}, 1
; GENERIC: CALLb {{.*}}@variadic_sum, csr_std{{.*}}implicit-def $d0

; An eight-byte-aligned local must be realigned when the ABI guarantees only
; four-byte stack alignment. The generic M68k ABI already guarantees enough
; alignment and does not need to mask the stack pointer.
define void @align8_local(ptr %out) {
entry:
  %p = alloca [8 x i8], align 8
  store ptr %p, ptr %out, align 4
  ret void
}

; NEXT-STACK-LABEL: align8_local:
; NEXT-STACK: and.l #-8, %d0
; GENERIC-STACK-LABEL: align8_local:
; GENERIC-STACK-NOT: and.l #-8, %d0
; GENERIC-STACK: rts
