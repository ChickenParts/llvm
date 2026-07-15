#!/usr/bin/env python3
"""Apply the first IA-16 full-matrix correctness batch.

This is intentionally an exact, assertion-heavy transformation.  It runs in a
GitHub Actions checkout where the full source tree is available, then the
workflow builds and tests the result before committing it.
"""

from __future__ import annotations

from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[2]


def read(rel: str) -> str:
    return (ROOT / rel).read_text()


def write(rel: str, text: str) -> None:
    path = ROOT / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text)


def replace_once(rel: str, old: str, new: str) -> None:
    text = read(rel)
    count = text.count(old)
    if count != 1:
        raise RuntimeError(f"{rel}: expected one exact match, found {count}")
    write(rel, text.replace(old, new, 1))


def regex_once(rel: str, pattern: str, replacement: str) -> None:
    text = read(rel)
    updated, count = re.subn(pattern, replacement, text, count=1, flags=re.S)
    if count != 1:
        raise RuntimeError(f"{rel}: expected one regex match, found {count}")
    write(rel, updated)


# ---------------------------------------------------------------------------
# Register information: an IA-16 pointer component lives in a 16-bit GPR.
# Far/huge pointers are illegal i32 values and are expanded into two i16 parts.
# ---------------------------------------------------------------------------
replace_once(
    "llvm/lib/Target/X86/X86RegisterInfo.cpp",
    """const TargetRegisterClass *
X86RegisterInfo::getPointerRegClass(unsigned Kind) const {
  assert(Kind == 0 && \"this should only be used for default cases\");
  if (IsTarget64BitLP64)
    return &X86::GR64RegClass;
  // If the target is 64bit but we have been told to use 32bit addresses,
  // we can still use 64-bit register as long as we know the high bits
  // are zeros.
  // Reflect that in the returned register class.
  return Is64Bit ? &X86::LOW32_ADDR_ACCESSRegClass : &X86::GR32RegClass;
}
""",
    """const TargetRegisterClass *
X86RegisterInfo::getPointerRegClass(unsigned Kind) const {
  assert(Kind == 0 && \"this should only be used for default cases\");
  // IA-16 has no allocatable 32-bit GPRs. Near pointers are i16 and far/huge
  // pointers are expanded by type legalization into segment/offset i16 parts.
  if (IsIA16)
    return &X86::GR16RegClass;
  if (IsTarget64BitLP64)
    return &X86::GR64RegClass;
  // If the target is 64bit but we have been told to use 32bit addresses,
  // we can still use 64-bit register as long as we know the high bits
  // are zeros.
  // Reflect that in the returned register class.
  return Is64Bit ? &X86::LOW32_ADDR_ACCESSRegClass : &X86::GR32RegClass;
}
""",
)

replace_once(
    "llvm/lib/Target/X86/X86RegisterInfo.cpp",
    """const TargetRegisterClass *
X86RegisterInfo::getCrossCopyRegClass(const TargetRegisterClass *RC) const {
  if (RC == &X86::CCRRegClass) {
    if (Is64Bit)
      return &X86::GR64RegClass;
    else
      return &X86::GR32RegClass;
  }
  return RC;
}
""",
    """const TargetRegisterClass *
X86RegisterInfo::getCrossCopyRegClass(const TargetRegisterClass *RC) const {
  if (RC == &X86::CCRRegClass) {
    if (Is64Bit)
      return &X86::GR64RegClass;
    if (IsIA16)
      return &X86::GR16RegClass;
    return &X86::GR32RegClass;
  }
  return RC;
}
""",
)

replace_once(
    "llvm/lib/Target/X86/X86RegisterInfo.cpp",
    """  switch (RC->getID()) {
  default:
    return 0;
  case X86::GR32RegClassID:
    return 4 - FPDiff;
""",
    """  switch (RC->getID()) {
  default:
    return 0;
  case X86::GR16RegClassID:
    // Seven architectural GPRs excluding SP, minus BP when used as the
    // mandatory IA-16 frame pointer.
    return 7 - FPDiff;
  case X86::GR32RegClassID:
    return 4 - FPDiff;
""",
)

replace_once(
    "llvm/lib/Target/X86/X86RegisterInfo.cpp",
    """const MCPhysReg *
X86RegisterInfo::getIPRACSRegs(const MachineFunction *MF) const {
  return Is64Bit ? CSR_IPRA_64_SaveList : CSR_IPRA_32_SaveList;
}
""",
    """const MCPhysReg *
X86RegisterInfo::getIPRACSRegs(const MachineFunction *MF) const {
  if (IsIA16)
    return CSR_16_SaveList;
  return Is64Bit ? CSR_IPRA_64_SaveList : CSR_IPRA_32_SaveList;
}
""",
)

replace_once(
    "llvm/lib/Target/X86/X86RegisterInfo.cpp",
    """  if (!ST.is64Bit())
    return llvm::any_of(
               SmallVector<MCRegister>{X86::EAX, X86::ECX, X86::EDX},
               [&](MCRegister &RegA) { return IsSubReg(RegA, Reg); }) ||
           (ST.hasMMX() && X86::VR64RegClass.contains(Reg));

  CallingConv::ID CC = MF.getFunction().getCallingConv();
""",
    """  CallingConv::ID CC = MF.getFunction().getCallingConv();
  if (ST.is16Bit()) {
    // Normal IA-16 conventions pass arguments on the stack. Watcom register
    // calling convention uses AX, DX, BX, CX in that order.
    if (CC != CallingConv::X86_WatCall)
      return false;
    return llvm::any_of(
        SmallVector<MCRegister>{X86::AX, X86::DX, X86::BX, X86::CX},
        [&](MCRegister &RegA) { return IsSubReg(RegA, Reg); });
  }

  if (!ST.is64Bit())
    return llvm::any_of(
               SmallVector<MCRegister>{X86::EAX, X86::ECX, X86::EDX},
               [&](MCRegister &RegA) { return IsSubReg(RegA, Reg); }) ||
           (ST.hasMMX() && X86::VR64RegClass.contains(Reg));
""",
)


# ---------------------------------------------------------------------------
# Cost/legality hooks must describe the 8086 addressing unit, not a 386 SIB.
# ---------------------------------------------------------------------------
replace_once(
    "llvm/lib/Target/X86/X86ISelLowering.cpp",
    """  // X86 supports extremely general addressing modes.
  CodeModel::Model M = getTargetMachine().getCodeModel();
""",
    """  // IA-16 ordinary memory operands use a 16-bit offset and have no SIB
  // byte. Far/huge/code pointers are lowered to explicit segment operations
  // before instruction selection and must never be folded as a flat address.
  if (Subtarget.is16Bit()) {
    if (AS == 3 || AS == 4 || AS == 6)
      return false;
    if (AM.Scale != 0 && AM.Scale != 1)
      return false;
    if (AM.BaseOffs < -static_cast<int64_t>(UINT16_MAX) ||
        AM.BaseOffs > static_cast<int64_t>(UINT16_MAX))
      return false;
  }

  // X86 supports extremely general addressing modes.
  CodeModel::Model M = getTargetMachine().getCodeModel();
""",
)

replace_once(
    "llvm/lib/Target/X86/X86ISelLowering.cpp",
    """MVT X86TargetLowering::getPreferredSwitchConditionType(LLVMContext &Context,
                                                       EVT ConditionVT) const {
  // Avoid 8 and 16 bit types because they increase the chance for unnecessary
  // zero-extensions.
  if (ConditionVT.getSizeInBits() < 32)
    return MVT::i32;
""",
    """MVT X86TargetLowering::getPreferredSwitchConditionType(LLVMContext &Context,
                                                       EVT ConditionVT) const {
  // IA-16 has no legal i32 register class. Keeping switch conditions in i16
  // avoids manufacturing an illegal type only to split it again.
  if (Subtarget.is16Bit())
    return MVT::i16;
  // Avoid 8 and 16 bit types because they increase the chance for unnecessary
  // zero-extensions.
  if (ConditionVT.getSizeInBits() < 32)
    return MVT::i32;
""",
)

replace_once(
    "llvm/lib/Target/X86/X86ISelDAGToDAG.cpp",
    """  if (Subtarget->is16Bit() &&
      AM.BaseType == X86ISelAddressMode::RegBase &&
      (AM.IndexReg.getNode() != nullptr || AM.Scale > 1)) {
    SDLoc DL(N);
""",
    """  if (Subtarget->is16Bit() &&
      AM.BaseType == X86ISelAddressMode::RegBase &&
      (AM.IndexReg.getNode() != nullptr || AM.Scale > 1)) {
    // This late materialization can only create legal i16 registers. Far/huge
    // i32 pointers must already have been decomposed by custom lowering.
    if (N.getSimpleValueType() != MVT::i16)
      return true;
    SDLoc DL(N);
""",
)


# ---------------------------------------------------------------------------
# Runtime: bounded binary long division and strict callee-save compliance.
# ---------------------------------------------------------------------------
write(
    "compiler-rt/lib/builtins/ia16/udivsi3.S",
    r"""// __udivsi3: 32-bit unsigned divide for IA-16
// Arguments: [BP+4]=dividend_lo, [BP+6]=dividend_hi,
//            [BP+8]=divisor_lo,  [BP+10]=divisor_hi
// Result: DX:AX = dividend / divisor
//
// Restoring binary long division. Runtime is bounded at 32 iterations for every
// non-zero divisor; unlike repeated subtraction this cannot take billions of
// iterations for values such as UINT32_MAX / 1.
    .code16
    .text
    .globl __udivsi3
__udivsi3:
    pushw   %bp
    movw    %sp, %bp
    subw    $12, %sp

    // Locals (little-endian words):
    //   [BP-12:BP-10] shifting dividend
    //   [BP-8 :BP-6 ] quotient
    //   [BP-4 :BP-2 ] remainder
    movw    4(%bp), %ax
    movw    %ax, -12(%bp)
    movw    6(%bp), %ax
    movw    %ax, -10(%bp)
    xorw    %ax, %ax
    movw    %ax, -8(%bp)
    movw    %ax, -6(%bp)
    movw    %ax, -4(%bp)
    movw    %ax, -2(%bp)

    // Division by zero is undefined in C; return zero deterministically.
    movw    8(%bp), %ax
    orw     10(%bp), %ax
    jz      .Ludiv32_done

    movw    $32, %cx
.Ludiv32_loop:
    // remainder = (remainder << 1) | dividend_msb
    shlw    $1, -4(%bp)
    rclw    $1, -2(%bp)
    testw   $0x8000, -10(%bp)
    jz      .Ludiv32_no_bit
    orw     $1, -4(%bp)
.Ludiv32_no_bit:

    // Consume the next dividend bit and make room in the quotient.
    shlw    $1, -12(%bp)
    rclw    $1, -10(%bp)
    shlw    $1, -8(%bp)
    rclw    $1, -6(%bp)

    // if (remainder >= divisor) { remainder -= divisor; quotient |= 1; }
    movw    -2(%bp), %ax
    cmpw    10(%bp), %ax
    ja      .Ludiv32_sub
    jb      .Ludiv32_next
    movw    -4(%bp), %ax
    cmpw    8(%bp), %ax
    jb      .Ludiv32_next
.Ludiv32_sub:
    movw    8(%bp), %ax
    subw    %ax, -4(%bp)
    movw    10(%bp), %ax
    sbbw    %ax, -2(%bp)
    orw     $1, -8(%bp)

.Ludiv32_next:
    decw    %cx
    jnz     .Ludiv32_loop

.Ludiv32_done:
    movw    -8(%bp), %ax
    movw    -6(%bp), %dx
    movw    %bp, %sp
    popw    %bp
    retw
""",
)

write(
    "compiler-rt/lib/builtins/ia16/umodsi3.S",
    r"""// __umodsi3: 32-bit unsigned modulo for IA-16
// Arguments: [BP+4]=dividend_lo, [BP+6]=dividend_hi,
//            [BP+8]=divisor_lo,  [BP+10]=divisor_hi
// Result: DX:AX = dividend % divisor
//
// Restoring binary long division with only the remainder retained.
    .code16
    .text
    .globl __umodsi3
__umodsi3:
    pushw   %bp
    movw    %sp, %bp
    subw    $8, %sp

    // [BP-8:BP-6] shifting dividend; [BP-4:BP-2] remainder.
    movw    4(%bp), %ax
    movw    %ax, -8(%bp)
    movw    6(%bp), %ax
    movw    %ax, -6(%bp)
    xorw    %ax, %ax
    movw    %ax, -4(%bp)
    movw    %ax, -2(%bp)

    movw    8(%bp), %ax
    orw     10(%bp), %ax
    jz      .Lumod32_done

    movw    $32, %cx
.Lumod32_loop:
    shlw    $1, -4(%bp)
    rclw    $1, -2(%bp)
    testw   $0x8000, -6(%bp)
    jz      .Lumod32_no_bit
    orw     $1, -4(%bp)
.Lumod32_no_bit:
    shlw    $1, -8(%bp)
    rclw    $1, -6(%bp)

    movw    -2(%bp), %ax
    cmpw    10(%bp), %ax
    ja      .Lumod32_sub
    jb      .Lumod32_next
    movw    -4(%bp), %ax
    cmpw    8(%bp), %ax
    jb      .Lumod32_next
.Lumod32_sub:
    movw    8(%bp), %ax
    subw    %ax, -4(%bp)
    movw    10(%bp), %ax
    sbbw    %ax, -2(%bp)

.Lumod32_next:
    decw    %cx
    jnz     .Lumod32_loop

.Lumod32_done:
    movw    -4(%bp), %ax
    movw    -2(%bp), %dx
    movw    %bp, %sp
    popw    %bp
    retw
""",
)

replace_once(
    "compiler-rt/lib/builtins/ia16/mulsi3.S",
    """    pushw   %bp
    movw    %sp, %bp
    pushw   %si
""",
    """    pushw   %bp
    movw    %sp, %bp
    pushw   %si
    pushw   %bx             // BX is callee-saved in the IA-16 C ABI
""",
)
replace_once(
    "compiler-rt/lib/builtins/ia16/mulsi3.S",
    """    popw    %si
    popw    %bp
    retw
""",
    """    popw    %bx
    popw    %si
    popw    %bp
    retw
""",
)


# ---------------------------------------------------------------------------
# Regression coverage for the corrected hooks.
# ---------------------------------------------------------------------------
write(
    "llvm/test/CodeGen/X86/ia16/pointer-register-class.ll",
    r"""; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 < %s | grep -v '\.cfi_' | FileCheck %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O2 < %s | grep -v '\.cfi_' | FileCheck %s

; A near pointer is a 16-bit value on IA-16. No generic register hook may
; inflate it to GR32 or emit an address-size override.

; CHECK-NOT: %eax
; CHECK-NOT: %ebx
; CHECK-NOT: %ecx
; CHECK-NOT: %edx
; CHECK-NOT: %esi
; CHECK-NOT: %edi
; CHECK-NOT: %ebp
; CHECK-NOT: %esp
; CHECK-NOT: addr32

; CHECK-LABEL: load_next:
; CHECK: movw
; CHECK: retw

define i16 @load_next(ptr %p) {
entry:
  %next = getelementptr i16, ptr %p, i16 1
  %value = load i16, ptr %next, align 2
  ret i16 %value
}

; CHECK-LABEL: select_i16:
; CHECK-NOT: cmpl
; CHECK-NOT: testl
; CHECK: retw

define i16 @select_i16(i16 %x) {
entry:
  switch i16 %x, label %default [
    i16 1, label %one
    i16 2, label %two
    i16 3, label %three
  ]
one:
  ret i16 11
two:
  ret i16 22
three:
  ret i16 33
default:
  ret i16 44
}
""",
)

print("IA-16 batch 1 transformations applied successfully")
