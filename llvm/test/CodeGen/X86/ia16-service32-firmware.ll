; REQUIRES: x86-registered-target
; RUN: split-file %s %t
; RUN: llc -mtriple=ia16-none-elf -mcpu=i386 -verify-machineinstrs %t/good.ll -o /dev/null
; RUN: not --crash llc -mtriple=ia16-none-elf -mcpu=i386 %t/forged.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=ASM
; RUN: not --crash llc -mtriple=ia16-none-elf -mcpu=i386 %t/wrong-mode.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=MODE
; RUN: not --crash llc -mtriple=ia16-none-elf -mcpu=i386 %t/wrong-full-mode.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=MODE
; RUN: not --crash llc -mtriple=ia16-none-elf -mcpu=i386 %t/outside.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=CONTEXT
; RUN: not --crash llc -mtriple=ia16-none-elf -mcpu=i386 %t/invalid.ll -o /dev/null 2>&1 | FileCheck %s --check-prefix=INVALID

; ASM: IA16 interrupt service helper does not permit inline assembly
; MODE: IA16 interrupt service helper requires the saved-vector firmware chain
; CONTEXT: IA16 saved-vector firmware chain requires an interrupt service32 function
; INVALID: invalid IA16 firmware frame chain mode

;--- good.ll
; The intrinsic is compiler-owned, has no marker attribute, and returns.
declare void @llvm.x86.ia16.firmware.frame32(i16, i8 immarg, i8 immarg)
define x86_ia16_intr_service32cc void @service(ptr addrspace(2) %a,
    ptr addrspace(2) %b, ptr addrspace(2) %c) #0 {
  call void @llvm.x86.ia16.firmware.frame32(i16 0, i8 0, i8 1)
  ret void
}
attributes #0 = { noipa noinline nounwind "ia16-interrupt-service32" "target-cpu"="i386"
                  "target-features"="+16bit-mode,+isa-386,-32bit-mode,-64bit-mode,-x87" }

;--- forged.ll
; A legacy marker must never authorize arbitrary inline assembly.
define x86_ia16_intr_service32cc void @service(ptr addrspace(2) %a,
    ptr addrspace(2) %b, ptr addrspace(2) %c) #0 {
  call void asm sideeffect "nop", ""() #1
  ret void
}
attributes #0 = { noipa noinline nounwind "ia16-interrupt-service32" "target-cpu"="i386"
                  "target-features"="+16bit-mode,+isa-386,-32bit-mode,-64bit-mode,-x87" }
attributes #1 = { "ia16-interrupt-service32-chain" }

;--- wrong-mode.ll
declare void @llvm.x86.ia16.firmware.frame32(i16, i8 immarg, i8 immarg)
define x86_ia16_intr_service32cc void @service(ptr addrspace(2) %a,
    ptr addrspace(2) %b, ptr addrspace(2) %c) #0 {
  call void @llvm.x86.ia16.firmware.frame32(i16 0, i8 0, i8 0)
  ret void
}
attributes #0 = { noipa noinline nounwind "ia16-interrupt-service32" "target-cpu"="i386"
                  "target-features"="+16bit-mode,+isa-386,-32bit-mode,-64bit-mode,-x87" }

;--- outside.ll
declare void @llvm.x86.ia16.firmware.frame32(i16, i8 immarg, i8 immarg)
define void @outside() {
  call void @llvm.x86.ia16.firmware.frame32(i16 0, i8 0, i8 1)
  ret void
}

;--- wrong-full-mode.ll
declare void @llvm.x86.ia16.firmware.frame32(i16, i8 immarg, i8 immarg)
define x86_ia16_intr_service32cc void @service(ptr addrspace(2) %a,
    ptr addrspace(2) %b, ptr addrspace(2) %c) #0 {
  call void @llvm.x86.ia16.firmware.frame32(i16 0, i8 0, i8 2)
  ret void
}
attributes #0 = { noipa noinline nounwind "ia16-interrupt-service32" "target-cpu"="i386"
                  "target-features"="+16bit-mode,+isa-386,-32bit-mode,-64bit-mode,-x87" }

;--- invalid.ll
declare void @llvm.x86.ia16.firmware.frame32(i16, i8 immarg, i8 immarg)
define void @invalid() {
  call void @llvm.x86.ia16.firmware.frame32(i16 0, i8 0, i8 3)
  ret void
}
