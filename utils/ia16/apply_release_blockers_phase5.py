#!/usr/bin/env python3
from pathlib import Path
import re
import sys

ROOT = Path(sys.argv[1] if len(sys.argv) > 1 else ".").resolve()


def read(rel):
    return (ROOT / rel).read_text()


def write(rel, text):
    (ROOT / rel).write_text(text)


def replace_once(rel, old, new):
    text = read(rel)
    count = text.count(old)
    if count != 1:
        raise RuntimeError(f"{rel}: expected one exact match, got {count}")
    write(rel, text.replace(old, new, 1))


# Restore the narrow target-internal EFLAGS classification. The complete IA-16
# suite passes with this classification; accepting every target i32 would risk
# hiding an unrelated illegal target data value.
rel = "llvm/lib/Target/X86/X86ISelLowering.cpp"
text = read(rel)
pattern = re.compile(
    r"bool X86TargetLowering::isTargetDAGValueTypeLegal\(SDValue V\) const \{.*?\n\}\n\n",
    re.S,
)
replacement = r'''bool X86TargetLowering::isTargetDAGValueTypeLegal(SDValue V) const {
  if (!Subtarget.is16Bit() || V.getValueType() != MVT::i32)
    return false;

  // A physical EFLAGS read is an opaque condition-code value, not a general
  // allocatable i32 integer.
  if (V.getOpcode() == ISD::CopyFromReg) {
    if (auto *Reg = dyn_cast<RegisterSDNode>(V.getOperand(1)))
      return Reg->getReg() == X86::EFLAGS;
    return false;
  }

  if (V.getOpcode() < ISD::BUILTIN_OP_END)
    return false;

  // Most shared X86 flag producers return EFLAGS as their final secondary
  // result. Ordinary target data results remain subject to normal type
  // legalization.
  if (V->getNumValues() > 1 && V.getResNo() + 1 == V->getNumValues())
    return true;

  switch (V.getOpcode()) {
  case X86ISD::CMP:
  case X86ISD::FCMP:
  case X86ISD::STRICT_FCMP:
  case X86ISD::STRICT_FCMPS:
  case X86ISD::BT:
    return V.getResNo() == 0;
  default:
    return false;
  }
}

'''
text, count = pattern.subn(replacement, text, count=1)
if count != 1:
    raise RuntimeError(f"{rel}: target-DAG legality hook not found")
write(rel, text)

# Restore normal X86 pressure-set generation. IA-16's crash is prevented by its
# source-order scheduling preference; changing pressure resources globally
# would perturb unrelated 32/64-bit scheduling.
rel = "llvm/lib/Target/X86/X86RegisterInfo.td"
old = r'''let GeneratePressureSet = 0 in {
def GR8_ABCD_L : RegisterClass<"X86", [i8], 8, (add AL, CL, DL, BL)>;
def GR8_ABCD_H : RegisterClass<"X86", [i8], 8, (add AH, CH, DH, BH)>;
def GR16_ABCD : RegisterClass<"X86", [i16], 16, (add AX, CX, DX, BX)>;
def GR32_ABCD : RegisterClass<"X86", [i32], 32, (add EAX, ECX, EDX, EBX)>;
def GR64_ABCD : RegisterClass<"X86", [i64], 64, (add RAX, RCX, RDX, RBX)>;
}
'''
new = r'''def GR8_ABCD_L : RegisterClass<"X86", [i8], 8, (add AL, CL, DL, BL)>;
def GR8_ABCD_H : RegisterClass<"X86", [i8], 8, (add AH, CH, DH, BH)>;
def GR16_ABCD : RegisterClass<"X86", [i16], 16, (add AX, CX, DX, BX)>;
def GR32_ABCD : RegisterClass<"X86", [i32], 32, (add EAX, ECX, EDX, EBX)>;
def GR64_ABCD : RegisterClass<"X86", [i64], 64, (add RAX, RCX, RDX, RBX)>;
'''
replace_once(rel, old, new)

print("phase5 over-broad workaround cleanup applied")
