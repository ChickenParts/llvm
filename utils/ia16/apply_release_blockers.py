#!/usr/bin/env python3
"""Apply the first post-acceptance IA-16 release-blocker fixes.

The transformations are exact and fail closed if the source has drifted.  This
script is consumed by the temporary branch executor and removed in the same
commit as the source changes.
"""

from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def read(path: str) -> str:
    return (ROOT / path).read_text()


def write(path: str, text: str) -> None:
    (ROOT / path).write_text(text)


def replace_once(path: str, old: str, new: str) -> None:
    text = read(path)
    count = text.count(old)
    if count != 1:
        raise RuntimeError(f"{path}: expected one exact match, found {count}")
    write(path, text.replace(old, new, 1))


# Target-specific DAG nodes may use target-private value types that are not
# legal general-purpose register types.  X86 EFLAGS is represented as i32 even
# for IA-16, where ordinary i32 values must remain illegal and split into i16
# parts.  Keep the generic-node assertions strict while allowing an illegal
# result on a target node, or an illegal generic-node operand produced by a
# target node.
replace_once(
    "llvm/lib/CodeGen/SelectionDAG/LegalizeDAG.cpp",
    '''#ifndef NDEBUG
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
''',
    '''#ifndef NDEBUG
  const bool IsTargetNode = Node->getOpcode() >= ISD::BUILTIN_OP_END;
  for (unsigned i = 0, e = Node->getNumValues(); i != e; ++i)
    assert((IsTargetNode ||
            TLI.getTypeAction(*DAG.getContext(), Node->getValueType(i)) ==
                TargetLowering::TypeLegal) &&
           "Unexpected illegal type!");

  for (const SDValue &Op : Node->op_values())
    assert((TLI.getTypeAction(*DAG.getContext(), Op.getValueType()) ==
                TargetLowering::TypeLegal ||
            Op.getOpcode() == ISD::TargetConstant ||
            Op.getOpcode() == ISD::Register ||
            Op.getOpcode() >= ISD::BUILTIN_OP_END) &&
           "Unexpected illegal type!");
#endif
''',
)

# The register-pressure scheduler assumes the legal i8 class describes the
# allocatable byte-register set.  On IA-16 only AL/BL/CL/DL exist; advertising
# the broad GR8 hierarchy lets pressure sets and later superclass inflation
# disagree.  Source scheduling is also the appropriate baseline for the
# in-order 8086/186/286 family and avoids applying the 32-bit x86 pressure model
# to a four-byte-register target.
replace_once(
    "llvm/lib/Target/X86/X86ISelLowering.cpp",
    '''  // For 64-bit, since we have so many registers, use the ILP scheduler.
  // For 32-bit, use the register pressure specific scheduling.
  // For Atom, always use ILP scheduling.
  if (Subtarget.isAtom())
    setSchedulingPreference(Sched::ILP);
  else if (Subtarget.is64Bit())
    setSchedulingPreference(Sched::ILP);
  else
    setSchedulingPreference(Sched::RegPressure);
''',
    '''  // IA-16 has four byte-capable registers and an in-order execution
  // model.  Preserve source order instead of applying the 32-bit x86 register
  // pressure scheduler, whose pressure sets assume the full GR8 hierarchy.
  // For Atom and 64-bit targets, retain the existing ILP preference.
  if (Subtarget.is16Bit())
    setSchedulingPreference(Sched::Source);
  else if (Subtarget.isAtom())
    setSchedulingPreference(Sched::ILP);
  else if (Subtarget.is64Bit())
    setSchedulingPreference(Sched::ILP);
  else
    setSchedulingPreference(Sched::RegPressure);
''',
)

replace_once(
    "llvm/lib/Target/X86/X86ISelLowering.cpp",
    '''  // Set up the register classes.
  addRegisterClass(MVT::i8, &X86::GR8RegClass);
  addRegisterClass(MVT::i16, &X86::GR16RegClass);
''',
    '''  // Set up the register classes.  IA-16 exposes only AL/BL/CL/DL as
  // allocatable byte registers; SI/DI/BP/SP have no byte subregister.
  addRegisterClass(MVT::i8, Subtarget.is16Bit()
                                ? &X86::GR8_ABCD_LRegClass
                                : &X86::GR8RegClass);
  addRegisterClass(MVT::i16, &X86::GR16RegClass);
''',
)

replace_once(
    "llvm/lib/Target/X86/X86RegisterInfo.cpp",
    '''  // A byte-capable IA-16 word class must never inflate back to unrestricted
  // GR16, which would reintroduce SI/DI/BP/SP as apparent byte registers.
  if (IsIA16 && X86::GR16_ABCDRegClass.hasSubClassEq(RC))
    return RC;
''',
    '''  // IA-16 byte values and byte-capable word values must never inflate
  // back to unrestricted GR8/GR16, which would reintroduce SI/DI/BP/SP as
  // apparent byte registers and make scheduler pressure sets inconsistent.
  if (IsIA16 &&
      (X86::GR8_ABCD_LRegClass.hasSubClassEq(RC) ||
       X86::GR16_ABCDRegClass.hasSubClassEq(RC)))
    return RC;
''',
)

# Strengthen the minimized acceptance reproducer so it exercises both the
# operation legalizer and machine verifier in debug builds.
replace_once(
    "llvm/test/CodeGen/X86/ia16/zext-load-i8-i16.ll",
    '''; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O1 < %s | FileCheck %s
''',
    '''; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O0 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 -verify-machineinstrs < %s | FileCheck %s
''',
)

write(
    "llvm/test/CodeGen/X86/ia16/byte-scheduler-pressure.ll",
    '''; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O2 -verify-machineinstrs < %s -o /dev/null
; RUN: llc -mtriple=ia16-none-elf -mcpu=80186 -O2 -verify-machineinstrs < %s -o /dev/null
;
; The legal i8 register class is AL/BL/CL/DL.  Scheduling and register
; allocation must not construct inconsistent pressure sets or widen byte values
; to SI/DI/BP/SP.

define i8 @add8(i8 %a, i8 %b, i8 %c, i8 %d) {
entry:
  %ab = add i8 %a, %b
  %cd = add i8 %c, %d
  %r = xor i8 %ab, %cd
  ret i8 %r
}

define i8 @byte_pressure(ptr %p, i16 %n) {
entry:
  %p0 = getelementptr i8, ptr %p, i16 %n
  %p1 = getelementptr i8, ptr %p0, i16 1
  %p2 = getelementptr i8, ptr %p0, i16 2
  %p3 = getelementptr i8, ptr %p0, i16 3
  %a = load i8, ptr %p0, align 1
  %b = load i8, ptr %p1, align 1
  %c = load i8, ptr %p2, align 1
  %d = load i8, ptr %p3, align 1
  %ab = add i8 %a, %b
  %cd = add i8 %c, %d
  %r = add i8 %ab, %cd
  ret i8 %r
}
''',
)

print("IA-16 legalizer and byte-scheduler blocker fixes applied")
