; RUN: llc -O0 -verify-machineinstrs < %s | FileCheck %s --check-prefix=O0
; RUN: llc -O2 -verify-machineinstrs < %s | FileCheck %s --check-prefix=O2

target triple = "i686-unknown-unknown"

%interrupt_frame = type { i32, i32, i32 }

@gpr_image = global ptr null
@return_flags = global i32 0

declare ptr @llvm.frameaddress.p0(i32 immarg)

define x86_intrcc void @handler(ptr byref(%interrupt_frame) %frame) nounwind #0 {
entry:
  %fp = call ptr @llvm.frameaddress.p0(i32 0)
  %gprs = getelementptr inbounds i8, ptr %fp, i32 4
  store ptr %gprs, ptr @gpr_image, align 4
  %eax.ptr = getelementptr inbounds i32, ptr %gprs, i32 7
  store i32 305419896, ptr %eax.ptr, align 4
  %flags.ptr = getelementptr inbounds %interrupt_frame, ptr %frame, i32 0, i32 2
  %flags = load i32, ptr %flags.ptr, align 4
  store i32 %flags, ptr @return_flags, align 4
  ret void
}

define x86_intrcc void @ordinary(ptr byval(%interrupt_frame) %frame) nounwind {
  ret void
}

define x86_intrcc void @mutable_frame(ptr byref(%interrupt_frame) %frame) nounwind #0 {
entry:
  %flags.ptr = getelementptr inbounds %interrupt_frame, ptr %frame, i32 0, i32 2
  %flags = load i32, ptr %flags.ptr, align 4
  %clear_cf = and i32 %flags, -2
  store i32 %clear_cf, ptr %flags.ptr, align 4
  ret void
}

attributes #0 = { "x86-interrupt-gprs"="1" uwtable }

; O0-LABEL: handler:
; O0:       pushal
; O0-NEXT:  .cfi_adjust_cfa_offset 32
; O0-NEXT:  .cfi_offset %eax, -8
; O0-NEXT:  .cfi_offset %ecx, -12
; O0-NEXT:  .cfi_offset %edx, -16
; O0-NEXT:  .cfi_offset %ebx, -20
; O0-NEXT:  .cfi_offset %ebp, -28
; O0-NEXT:  .cfi_offset %esi, -32
; O0-NEXT:  .cfi_offset %edi, -36
; O0:       leal 36(%ebp), %eax
; O0:       movl $305419896, 32(%ecx)
; O0:       movl 8(%eax), %eax
; O0:       popal
; O0:       iretl
; O0-LABEL: ordinary:
; O0-NOT:   pushal
; O0-NOT:   popal
; O0:       iretl
; O0-LABEL: mutable_frame:
; O0:       leal 36(%ebp), %[[FRAME:e[abcd]x]]
; O0:       movb {{.*}}, 8(%[[FRAME]])
; O0:       popal
; O0:       iretl
;
; O2-LABEL: handler:
; O2:       pushal
; O2-NEXT:  .cfi_adjust_cfa_offset 32
; O2-NEXT:  .cfi_offset %eax, -8
; O2-NEXT:  .cfi_offset %ecx, -12
; O2-NEXT:  .cfi_offset %edx, -16
; O2-NEXT:  .cfi_offset %ebx, -20
; O2-NEXT:  .cfi_offset %ebp, -28
; O2-NEXT:  .cfi_offset %esi, -32
; O2-NEXT:  .cfi_offset %edi, -36
; O2:       leal 4(%ebp),
; O2:       movl $305419896, 32(%ebp)
; O2:       movl 44(%ebp),
; O2:       popal
; O2:       iretl
; O2-LABEL: ordinary:
; O2-NOT:   pushal
; O2-NOT:   popal
; O2:       iretl
; O2-LABEL: mutable_frame:
; O2:       andb $-2, 44(%ebp)
; O2:       popal
; O2:       iretl
