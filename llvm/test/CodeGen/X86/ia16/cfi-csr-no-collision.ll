; Regression test for "Different saved locations for the same CSR" CFI
; abort hit by IA-16 interrupt handlers, far-pointer functions, and the
; LES/LDS test.
;
; Cause: AX/CX/DX/BX in 16-bit X86 register info had no DwarfRegNum
; declaration. getDwarfRegNum returned an invalid value for them, every
; .cfi_offset directive emitted for those registers got a garbage DWARF
; register number, and the CFIInstrInserter pass aborted because all the
; collisions hashed to the same DWARF reg with different stack offsets.
;
; Fix: add DwarfRegNum<[-2, N, N]> to AX/CX/DX/BX matching their 32-bit
; super-regs (EAX/ECX/EDX/EBX), parallel to what was already done for
; SI/DI/BP/SP.

; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O0 < %s | FileCheck %s

; Interrupt handler — pushes all GP regs + DS/ES; needs distinct DWARF
; numbers for AX/CX/DX/BX to avoid the CSR-collision crash.
define x86_intrcc void @timer() {
  ret void
}

; CHECK-LABEL: timer:
; All four GP saves get distinct DWARF register numbers; they were all
; collapsing to garbage before the fix.
; CHECK-DAG: .cfi_offset %eax, -{{[0-9]+}}
; CHECK-DAG: .cfi_offset %ecx, -{{[0-9]+}}
; CHECK-DAG: .cfi_offset %edx, -{{[0-9]+}}
; CHECK-DAG: .cfi_offset %ebx, -{{[0-9]+}}
; CHECK-DAG: .cfi_offset %si, -{{[0-9]+}}
; CHECK-DAG: .cfi_offset %edi, -{{[0-9]+}}
; The pre-fix bug printed "<badreg>" for AX/CX/DX/BX. Make sure that
; never reappears.
; CHECK-NOT: <badreg>
