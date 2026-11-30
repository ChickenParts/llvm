; RUN: not llc -mtriple=i386-unknown-linux-elf -relocation-model=static \
; RUN:   -o /dev/null %s 2>&1 | FileCheck %s --check-prefix=BAD-SIGNATURE
; RUN: not llc -mtriple=x86_64-unknown-linux-gnu -relocation-model=static \
; RUN:   -o /dev/null %s 2>&1 | FileCheck %s --check-prefix=BAD-TARGET
; RUN: not llc -mtriple=i386-unknown-linux-elf -relocation-model=static \
; RUN:   -mattr=+16bit-mode -o /dev/null %s 2>&1 \
; RUN:   | FileCheck %s --check-prefix=BAD-TARGET

; BAD-SIGNATURE: invalid x86-owned-exception32 function 'bad_signature': requires the C ABI signature void (ptr addrspace(0), i32)
; BAD-TARGET: invalid x86-owned-exception32 function 'bad_signature': is supported only for 32-bit x86 ELF targets
define void @bad_signature(ptr %state) nounwind #0 {
entry:
  ret void
}

attributes #0 = {
  "x86-owned-exception32-stack-top"="exception_stack_top"
  "x86-owned-exception32-data-selector"="32"
  "x86-owned-exception32-stack-selector"="48"
}
