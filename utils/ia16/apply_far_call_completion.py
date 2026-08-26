#!/usr/bin/env python3
"""Apply the IA-16 caller-side far-call completion slice.

The script is intentionally strict and idempotent.  It is consumed by the
matching GitHub Actions validation workflow, which commits only after an
assertions-enabled X86 build and focused regression tests pass.
"""

from pathlib import Path


def replace_once(path: str, old: str, new: str) -> None:
    p = Path(path)
    text = p.read_text()
    if new in text:
        return
    count = text.count(old)
    if count != 1:
        raise SystemExit(f"{path}: expected one patch anchor, found {count}")
    p.write_text(text.replace(old, new, 1))


replace_once(
    "llvm/lib/Target/X86/X86ISelLoweringCall.cpp",
    '#include "X86FrameLowering.h"\n#include "X86ISelLowering.h"\n',
    '#include "X86FrameLowering.h"\n#include "X86IA16CallUtils.h"\n#include "X86ISelLowering.h"\n',
)

replace_once(
    "llvm/lib/Target/X86/X86ISelLoweringCall.cpp",
    """  bool IsCFICall = IsIndirectCall && CLI.CFIType;
  const Module *M = MF.getFunction().getParent();

  // If the indirect call target has the nocf_check attribute, the call needs
""",
    """  bool IsCFICall = IsIndirectCall && CLI.CFIType;
  const Module *M = MF.getFunction().getParent();
  const bool IsIA16FarCall =
      Subtarget.is16Bit() &&
      ((CB && llvm::isIA16FarCall(*CB)) ||
       CallConv == CallingConv::X86_Far16);

  // If the indirect call target has the nocf_check attribute, the call needs
""",
)

replace_once(
    "llvm/lib/Target/X86/X86ISelLoweringCall.cpp",
    """  // Build a sequence of copy-to-reg nodes chained together with token chain
  // and glue operands which copy the outgoing args into registers.
  SDValue InGlue;
""",
    """  // CALL FAR has no register-indirect 16:16 form.  Preserve an arbitrary
  // far function pointer as a four-byte segment:offset object in the local
  // near stack frame, then select the architectural m16:16 call form.  Do this
  // before the glued argument-register copies so the required store cannot be
  // scheduled between those copies and the call.
  const bool IsDirectIA16FarCall =
      IsIA16FarCall && (isa<GlobalAddressSDNode>(Callee) ||
                        isa<ExternalSymbolSDNode>(Callee));
  const bool IsIndirectIA16FarCall =
      IsIA16FarCall && !IsDirectIA16FarCall;
  if (IsIndirectIA16FarCall) {
    if (Callee.getValueType() != MVT::i32)
      report_fatal_error(
          "IA-16 indirect far call requires a 16:16 code pointer");

    int FarCalleeFI =
        MF.getFrameInfo().CreateStackObject(4, Align(2), false);
    SDValue FarCalleeSlot = DAG.getFrameIndex(
        FarCalleeFI, getPointerTy(DAG.getDataLayout()));
    Chain = DAG.getStore(
        Chain, dl, Callee, FarCalleeSlot,
        MachinePointerInfo::getFixedStack(MF, FarCalleeFI), Align(2));
    Callee = FarCalleeSlot;
  }

  // Build a sequence of copy-to-reg nodes chained together with token chain
  // and glue operands which copy the outgoing args into registers.
  SDValue InGlue;
""",
)

replace_once(
    "llvm/lib/Target/X86/X86ISelLoweringCall.cpp",
    """  } else if (CallConv == CallingConv::X86_Far16) {
    Chain = DAG.getNode(X86ISD::FARCALL, dl, NodeTys, Ops);
  } else {
""",
    """  } else if (IsIndirectIA16FarCall) {
    Chain = DAG.getNode(X86ISD::FARCALL_MEM, dl, NodeTys, Ops);
  } else if (IsIA16FarCall) {
    Chain = DAG.getNode(X86ISD::FARCALL, dl, NodeTys, Ops);
  } else {
""",
)

replace_once(
    "llvm/lib/Target/X86/X86InstrIA16.td",
    """def X86farcall32 : SDNode<\"X86ISD::FARCALL\", SDT_X86FarCall32,
                          [SDNPHasChain, SDNPOutGlue, SDNPOptInGlue,
                           SDNPVariadic]>;

// Direct far calls carry a 16-bit offset relocation and a segment relocation.
""",
    """def X86farcall32 : SDNode<\"X86ISD::FARCALL\", SDT_X86FarCall32,
                          [SDNPHasChain, SDNPOutGlue, SDNPOptInGlue,
                           SDNPVariadic]>;

// Indirect CALL FAR consumes the near address of an m16:16 object.  Keeping
// this distinct from FARCALL prevents legalization or load folding from
// discarding the segment half of a full-width code pointer.
def X86farcallmem : SDNode<\"X86ISD::FARCALL_MEM\", SDT_X86Call,
                           [SDNPHasChain, SDNPOutGlue, SDNPOptInGlue,
                            SDNPVariadic]>;

// Direct far calls carry a 16-bit offset relocation and a segment relocation.
""",
)

replace_once(
    "llvm/lib/Target/X86/X86InstrIA16.td",
    """def : Pat<(X86farcall32 (i32 texternalsym:$dst)),
          (FARCALL16i texternalsym:$dst, 0)>, Requires<[In16BitMode]>;
""",
    """def : Pat<(X86farcall32 (i32 texternalsym:$dst)),
          (FARCALL16i texternalsym:$dst, 0)>, Requires<[In16BitMode]>;

// The caller-side lowering stores an arbitrary 16:16 function pointer in a
// four-byte near stack object and passes that object's address to this node.
def : Pat<(X86farcallmem addr:$dst),
          (FARCALL16m addr:$dst)>, Requires<[In16BitMode]>;
""",
)

Path("clang/test/CodeGen/X86/ia16-far-calls.c").write_text(
    r'''// REQUIRES: x86-registered-target
// RUN: %clang -target ia16-none-elf -mcpu=8086 -mmemory-model=small -O1 -S %s -o - | FileCheck %s --check-prefixes=COMMON,SMALL
// RUN: %clang -target ia16-none-elf -mcpu=8086 -mmemory-model=medium -O1 -S %s -o - | FileCheck %s --check-prefixes=COMMON,FAR-MODEL
// RUN: %clang -target ia16-none-elf -mcpu=8086 -mmemory-model=large -O1 -S %s -o - | FileCheck %s --check-prefixes=COMMON,FAR-MODEL

extern void model_target(unsigned short);
extern void __far explicit_far_target(unsigned short);
typedef void (__far *far_function)(unsigned short);

void call_model_target(unsigned short value) {
// SMALL-LABEL: call_model_target:
// SMALL: callw model_target
// FAR-MODEL-LABEL: call_model_target:
// FAR-MODEL: lcallw
  model_target(value);
}

void call_explicit_far_target(unsigned short value) {
// COMMON-LABEL: call_explicit_far_target:
// COMMON: lcallw
  explicit_far_target(value);
}

void call_far_pointer(far_function target, unsigned short value) {
// COMMON-LABEL: call_far_pointer:
// COMMON: lcallw *
// COMMON-NOT: callw *
  target(value);
}

void __far explicit_far_definition(unsigned short value) {
// COMMON-LABEL: explicit_far_definition:
// COMMON: lretw
  (void)value;
}
'''
)
