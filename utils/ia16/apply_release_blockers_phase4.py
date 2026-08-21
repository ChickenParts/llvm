#!/usr/bin/env python3
from pathlib import Path
import re
import sys

ROOT = Path(sys.argv[1] if len(sys.argv) > 1 else ".").resolve()


def read(rel):
    return (ROOT / rel).read_text()


def write(rel, text):
    path = ROOT / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text)


def replace_once(rel, old, new):
    text = read(rel)
    count = text.count(old)
    if count != 1:
        raise RuntimeError(f"{rel}: expected one exact match, got {count}")
    write(rel, text.replace(old, new, 1))


# IA-16 deliberately uses i32 for opaque X86 target DAG state such as EFLAGS,
# while ordinary generic i32 values remain illegal and are split by type
# legalization.  LegalizeDAG reaches all target nodes, not just the common
# compare forms, so recognize the full target-opcode namespace rather than an
# incomplete hand-maintained opcode list.
rel = "llvm/lib/Target/X86/X86ISelLowering.cpp"
text = read(rel)
pattern = re.compile(
    r"bool X86TargetLowering::isTargetDAGValueTypeLegal\(SDValue V\) const \{.*?\n\}\n\n",
    re.S,
)
replacement = r'''bool X86TargetLowering::isTargetDAGValueTypeLegal(SDValue V) const {
  if (!Subtarget.is16Bit() || V.getValueType() != MVT::i32)
    return false;

  // A physical EFLAGS read is an opaque condition-code value, not an
  // allocatable general-purpose i32 value.
  if (V.getOpcode() == ISD::CopyFromReg) {
    if (auto *Reg = dyn_cast<RegisterSDNode>(V.getOperand(1)))
      return Reg->getReg() == X86::EFLAGS;
    return false;
  }

  // Shared X86 target DAG nodes conventionally represent EFLAGS and other
  // target-owned tokens as i32.  Generic i32 operations are still rejected and
  // split into i16 words before operation legalization.
  return V.getOpcode() >= ISD::BUILTIN_OP_END;
}

'''
text, count = pattern.subn(replacement, text, count=1)
if count != 1:
    raise RuntimeError(f"{rel}: target-DAG legality hook not found")
write(rel, text)

# The ABCD register classes are allocation constraints, not independent
# hardware resources.  Generating pressure sets for both GR8/GR16 and their
# overlapping ABCD subsets double-applies signed pressure deltas after the
# byte-register refinement and causes unsigned PSet underflow in the scheduler.
# Keep the classes and their allocation semantics while suppressing only the
# redundant pressure sets.
rel = "llvm/lib/Target/X86/X86RegisterInfo.td"
old = r'''def GR8_ABCD_L : RegisterClass<"X86", [i8], 8, (add AL, CL, DL, BL)>;
def GR8_ABCD_H : RegisterClass<"X86", [i8], 8, (add AH, CH, DH, BH)>;
def GR16_ABCD : RegisterClass<"X86", [i16], 16, (add AX, CX, DX, BX)>;
def GR32_ABCD : RegisterClass<"X86", [i32], 32, (add EAX, ECX, EDX, EBX)>;
def GR64_ABCD : RegisterClass<"X86", [i64], 64, (add RAX, RCX, RDX, RBX)>;
'''
new = r'''let GeneratePressureSet = 0 in {
def GR8_ABCD_L : RegisterClass<"X86", [i8], 8, (add AL, CL, DL, BL)>;
def GR8_ABCD_H : RegisterClass<"X86", [i8], 8, (add AH, CH, DH, BH)>;
def GR16_ABCD : RegisterClass<"X86", [i16], 16, (add AX, CX, DX, BX)>;
def GR32_ABCD : RegisterClass<"X86", [i32], 32, (add EAX, ECX, EDX, EBX)>;
def GR64_ABCD : RegisterClass<"X86", [i64], 64, (add RAX, RCX, RDX, RBX)>;
}
'''
replace_once(rel, old, new)

write(
    "llvm/test/CodeGen/X86/ia16/byte-pressure-scheduler.ll",
    r'''; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O2 -verify-machineinstrs < %s | FileCheck %s

; Stress overlapping byte and word live ranges through the machine scheduler.
; The ABCD classes constrain allocation, but must not create duplicate pressure
; resources that underflow RegPressureTracker.

; CHECK-LABEL: byte_pressure_scheduler:
; CHECK: addb
; CHECK: retw

define i8 @byte_pressure_scheduler(i8 %a, i8 %b, i8 %c, i8 %d) {
  %ab = add i8 %a, %b
  %cd = add i8 %c, %d
  %x = xor i8 %ab, %cd
  %y = add i8 %x, %a
  ret i8 %y
}
''',
)

print("phase4 target-DAG and pressure-set transformations applied")
