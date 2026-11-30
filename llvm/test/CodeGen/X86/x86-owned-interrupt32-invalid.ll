; RUN: not llc -mtriple=x86_64-unknown-linux-gnu -o /dev/null %s 2>&1 | FileCheck %s --check-prefix=BAD-TARGET
; RUN: not llc -mtriple=i386-unknown-linux-elf -relocation-model=static -o /dev/null %s 2>&1 | FileCheck %s --check-prefix=BAD-SELECTOR
; RUN: not llc -mtriple=i386-unknown-linux-elf -mattr=+16bit-mode -relocation-model=static -o /dev/null %s 2>&1 | FileCheck %s --check-prefix=BAD-TARGET
; RUN: not llc -mtriple=i386-unknown-linux-elf -mattr=+64bit-mode -relocation-model=static -o /dev/null %s 2>&1 | FileCheck %s --check-prefix=BAD-TARGET

; BAD-TARGET: invalid x86-owned-interrupt32 function 'owned_gate': is supported only for 32-bit x86 ELF targets
; BAD-SELECTOR: invalid x86-owned-interrupt32 function 'owned_gate': requires a raw stack symbol and nonzero ring-0 GDT selectors in unsigned decimal
define void @owned_gate(ptr %state) nounwind #0 {
entry:
  ret void
}

attributes #0 = {
  "x86-owned-interrupt32-stack-top"="gate_stack_top"
  "x86-owned-interrupt32-data-selector"="32"
  "x86-owned-interrupt32-stack-selector"="9"
}
