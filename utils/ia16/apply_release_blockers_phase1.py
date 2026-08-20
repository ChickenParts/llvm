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


# Keep frontend and backend DataLayouts identical and put stack allocations in
# the explicit 16-bit near-data address space even in compact/large models.
for rel in (
    "llvm/lib/TargetParser/TargetDataLayout.cpp",
    "clang/lib/Basic/Targets/X86.h",
):
    replace_once(
        rel,
        "-f32:16:32-f64:16:64-a:0:16-n8:16-S16",
        "-f32:16:32-f64:16:64-a:0:16-A2-n8:16-S16",
    )

# Give operation legalization a narrowly-scoped target hook for opaque target
# DAG values. IA-16 X86 EFLAGS are represented as i32 by the shared X86 DAG,
# but are not an allocatable 32-bit integer and must not make ordinary i32 legal.
rel = "llvm/include/llvm/CodeGen/TargetLowering.h"
text = read(rel)
needle = "  virtual SDValue LowerOperation(SDValue Op, SelectionDAG &DAG) const"
pos = text.find(needle)
if pos < 0:
    raise RuntimeError(f"{rel}: LowerOperation declaration not found")
insert = """  /// Return true when a target-specific SelectionDAG value is deliberately
  /// represented with a type that is not otherwise legal for general values.
  /// This is intended for opaque target state such as condition-code tokens;
  /// it must not be used to make ordinary values bypass type legalization.
  virtual bool isTargetDAGValueTypeLegal(SDValue V) const { return false; }

"""
if "isTargetDAGValueTypeLegal" in text:
    raise RuntimeError(f"{rel}: hook already present")
write(rel, text[:pos] + insert + text[pos:])

rel = "llvm/lib/Target/X86/X86ISelLowering.h"
text = read(rel)
needle = "    SDValue LowerOperation(SDValue Op, SelectionDAG &DAG) const override;"
pos = text.find(needle)
if pos < 0:
    raise RuntimeError(f"{rel}: LowerOperation override not found")
insert = """    bool isTargetDAGValueTypeLegal(SDValue V) const override;

"""
if "isTargetDAGValueTypeLegal" in text:
    raise RuntimeError(f"{rel}: hook already present")
write(rel, text[:pos] + insert + text[pos:])

rel = "llvm/lib/CodeGen/SelectionDAG/LegalizeDAG.cpp"
old = """#ifndef NDEBUG
  for (unsigned i = 0, e = Node->getNumValues(); i != e; ++i)
    assert(TLI.getTypeAction(*DAG.getContext(), Node->getValueType(i)) ==
             TargetLowering::TypeLegal &&
           "Unexpected illegal type!");

  for (const SDValue &Op : Node->op_values())
    assert((TLI.getTypeAction(*DAG.getContext(), Op.getValueType()) ==
              TargetLowering::TypeLegal ||
            Op.getOpcode() == ISD::TargetConstant ||
            Op.getOpcode() == ISD::Register) &&
            "Unexpected illegal type!");
#endif
"""
new = """#ifndef NDEBUG
  auto IsLegalValue = [&](SDValue V) {
    return TLI.getTypeAction(*DAG.getContext(), V.getValueType()) ==
               TargetLowering::TypeLegal ||
           TLI.isTargetDAGValueTypeLegal(V);
  };

  for (unsigned I = 0, E = Node->getNumValues(); I != E; ++I)
    assert(IsLegalValue(SDValue(Node, I)) && "Unexpected illegal type!");

  for (const SDValue &Op : Node->op_values())
    assert((IsLegalValue(Op) || Op.getOpcode() == ISD::TargetConstant ||
            Op.getOpcode() == ISD::Register) &&
           "Unexpected illegal type!");
#endif
"""
replace_once(rel, old, new)

rel = "llvm/lib/Target/X86/X86ISelLowering.cpp"
text = read(rel)
needle = "X86TargetLowering::X86TargetLowering(const X86TargetMachine &TM,"
pos = text.find(needle)
if pos < 0:
    raise RuntimeError(f"{rel}: constructor not found")
impl = """bool X86TargetLowering::isTargetDAGValueTypeLegal(SDValue V) const {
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

  // Shared X86 target nodes conventionally use i32 for EFLAGS. Most flag
  // producers return flags as their final secondary result. IA-16 keeps that
  // target-internal representation while ordinary i32 values remain illegal
  // and are split into i16 words by type legalization.
  if (V->getNumValues() > 1 && V.getResNo() + 1 == V->getNumValues())
    return true;

  // Compare-like nodes consist solely of the EFLAGS value (strict compares
  // additionally return a chain, so their flags are result zero).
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

"""
if "bool X86TargetLowering::isTargetDAGValueTypeLegal" in text:
    raise RuntimeError(f"{rel}: hook implementation already present")
write(rel, text[:pos] + impl + text[pos:])

# The generic x86 register-pressure scheduler assumes the 32/64-bit pressure
# hierarchy. Keep the machine scheduler enabled on IA-16, but use source-order
# scheduling rather than feeding overlapping byte/word pressure sets to that
# strategy.
replace_once(
    rel,
    """  if (Subtarget.isAtom())
    setSchedulingPreference(Sched::ILP);
  else if (Subtarget.is64Bit())
    setSchedulingPreference(Sched::ILP);
  else
    setSchedulingPreference(Sched::RegPressure);
""",
    """  if (Subtarget.is16Bit())
    setSchedulingPreference(Sched::Source);
  else if (Subtarget.isAtom())
    setSchedulingPreference(Sched::ILP);
  else if (Subtarget.is64Bit())
    setSchedulingPreference(Sched::ILP);
  else
    setSchedulingPreference(Sched::RegPressure);
""",
)

# Materialize AS3 far-pointer GEPs in the late segmented-pointer pass. 8086
# addressing has a signed 16-bit displacement, so a large but valid unsigned
# offset must be added to the offset half instead of being folded into ModR/M.
rel = "llvm/lib/Target/X86/X86ExpandCrossASMemcpy.cpp"
old = """      if (auto *GEP = dyn_cast<GetElementPtrInst>(I)) {
        if (GEP->getPointerAddressSpace() != HugeDataAS)
          continue;
        Value *Offset = computeGEPOffset(Builder, *GEP, DL);
        if (!Offset) {
          diagnoseUnsupported(F, *GEP,
                              "unsupported scalable huge-pointer GEP");
          continue;
        }
        Value *Base = linearizeHugePointer(Builder, GEP->getPointerOperand(),
                                           "huge.gep.base");
        Value *Linear = Builder.CreateAdd(Base, Offset, "huge.gep.linear");
        Value *Result = canonicalHugePointer(Builder, Linear, "huge.gep");
        GEP->replaceAllUsesWith(Result);
        GEP->eraseFromParent();
        Changed = true;
        continue;
      }
"""
new = """      if (auto *GEP = dyn_cast<GetElementPtrInst>(I)) {
        unsigned AS = GEP->getPointerAddressSpace();
        if (AS != FarDataAS && AS != HugeDataAS)
          continue;
        Value *Offset = computeGEPOffset(Builder, *GEP, DL);
        if (!Offset) {
          diagnoseUnsupported(
              F, *GEP, AS == HugeDataAS
                           ? "unsupported scalable huge-pointer GEP"
                           : "unsupported scalable far-pointer GEP");
          continue;
        }

        Value *Result;
        if (AS == HugeDataAS) {
          Value *Base = linearizeHugePointer(
              Builder, GEP->getPointerOperand(), "huge.gep.base");
          Value *Linear = Builder.CreateAdd(Base, Offset, "huge.gep.linear");
          Result = canonicalHugePointer(Builder, Linear, "huge.gep");
        } else {
          Value *Packed = Builder.CreatePtrToInt(
              GEP->getPointerOperand(), Builder.getInt32Ty(),
              "far.gep.packed");
          Value *Segment = Builder.CreateAnd(Packed, 0xffff0000,
                                             "far.gep.segment");
          Value *BaseOffset =
              Builder.CreateAnd(Packed, 0xffff, "far.gep.base.offset");
          Value *NewOffset = Builder.CreateAnd(
              Builder.CreateAdd(BaseOffset, Offset, "far.gep.offset.sum"),
              0xffff, "far.gep.offset");
          Value *NewPacked =
              Builder.CreateOr(Segment, NewOffset, "far.gep.repacked");
          Result = Builder.CreateIntToPtr(NewPacked, GEP->getType(),
                                          "far.gep.ptr");
        }

        GEP->replaceAllUsesWith(Result);
        GEP->eraseFromParent();
        Changed = true;
        continue;
      }
"""
replace_once(rel, old, new)

write(
    "llvm/test/CodeGen/X86/ia16/eflags-type-legalization.ll",
    r"""; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O2 -verify-machineinstrs < %s | FileCheck %s

@g = external global i8

define i16 @load_zext_compare() {
; CHECK-LABEL: load_zext_compare:
; CHECK: cmp
; CHECK: retw
  %v = load i8, ptr @g, align 1
  %z = zext i8 %v to i16
  %c = icmp ult i16 %z, 7
  %r = select i1 %c, i16 1, i16 0
  ret i16 %r
}
""",
)

write(
    "llvm/test/CodeGen/X86/ia16/add8-source-scheduler.ll",
    r"""; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O2 -verify-machineinstrs < %s | FileCheck %s

; CHECK-LABEL: add8_scheduler:
; CHECK: addb
; CHECK: retw

define i8 @add8_scheduler(i8 %a, i8 %b, i8 %c) {
  %x = add i8 %a, %b
  %y = xor i8 %x, %c
  ret i8 %y
}
""",
)

write(
    "llvm/test/CodeGen/X86/ia16/far-gep-large-displacement.ll",
    r"""; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O2 -verify-machineinstrs < %s | FileCheck %s

%large = type { [40000 x i8], i16 }

; CHECK-LABEL: load_large_far_member:
; CHECK-NOT: addr32
; CHECK: movw
; CHECK: retw

define i16 @load_large_far_member(ptr addrspace(3) %p) {
  %field = getelementptr %large, ptr addrspace(3) %p, i16 0, i32 1
  %v = load i16, ptr addrspace(3) %field, align 2
  ret i16 %v
}
""",
)

print("phase1 release-blocker transformations applied")
