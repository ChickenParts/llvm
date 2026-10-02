; RUN: not --crash llc -mtriple=ia16-none-elf -mcpu=i386 %s -o /dev/null 2>&1 | FileCheck %s

define x86_ia16_intr_service32cc void @missing_noipa(
    ptr addrspace(2) %saved, ptr addrspace(2) %frame,
    ptr addrspace(2) %state) #0 {
  ret void
}

attributes #0 = { noinline "ia16-interrupt-service32" "target-cpu"="i386"
                  "target-features"="+16bit-mode,-32bit-mode,-64bit-mode,-x87" }

; CHECK: IA16 interrupt service helper requires the noipa attribute
