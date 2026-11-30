; RUN: not --crash llc -mtriple=ia16-pc-msdos -mcpu=i386 -target-abi=small \
; RUN:   -verify-machineinstrs < %s 2>&1 | FileCheck %s

target triple = "ia16-pc-msdos"

define void @far_entry(ptr addrspace(2) %state) #0 {
entry:
  ret void
}

attributes #0 = { noinline noipa nounwind "disable-tail-calls"="true"
                   "ia16-far-entry32-stack-top"="__far_entry_stack_top"
                   "target-cpu"="i386"
                   "target-features"="+isa-386,+32bit-mode,-16bit-mode,-64bit-mode,-x87" }

; CHECK: IA16 far entry32 requires 16-bit code mode
