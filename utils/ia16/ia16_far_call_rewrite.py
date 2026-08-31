"""Pure source rewrite for IA-16 direct and indirect far calls."""

from __future__ import annotations


def replace_once(text: str, old: str, new: str, label: str) -> str:
    if new in text:
        return text
    count = text.count(old)
    if count != 1:
        raise RuntimeError(f"{label}: expected one patch anchor, found {count}")
    return text.replace(old, new, 1)


def patch_call_lowering(text: str) -> str:
    text = replace_once(
        text,
        '#include "X86FrameLowering.h"\n#include "X86ISelLowering.h"\n',
        '#include "X86FrameLowering.h"\n#include "X86IA16CallUtils.h"\n#include "X86ISelLowering.h"\n',
        "X86ISelLoweringCall include",
    )

    text = replace_once(
        text,
        """static void errorUnsupported(SelectionDAG &DAG, const SDLoc &dl,
                             const char *Msg) {
  MachineFunction &MF = DAG.getMachineFunction();
  DAG.getContext()->diagnose(
      DiagnosticInfoUnsupported(MF.getFunction(), Msg, dl.getDebugLoc()));
}
""",
        """static void errorUnsupported(SelectionDAG &DAG, const SDLoc &dl,
                             const char *Msg) {
  MachineFunction &MF = DAG.getMachineFunction();
  DAG.getContext()->diagnose(
      DiagnosticInfoUnsupported(MF.getFunction(), Msg, dl.getDebugLoc()));
}

static unsigned getIA16CallAddressSpace(
    const TargetLowering::CallLoweringInfo &CLI, SDValue Callee) {
  if (CLI.CB)
    return CLI.CB->getCalledOperand()->getType()->getPointerAddressSpace();
  if (const auto *GA = dyn_cast<GlobalAddressSDNode>(Callee))
    return GA->getGlobal()->getAddressSpace();
  if (isa<ExternalSymbolSDNode>(Callee))
    return CLI.DAG.getDataLayout().getProgramAddressSpace();

  // A non-symbol i32 callee in IA-16 is a packed 16:16 code pointer. Near
  // code pointers remain i16 even when the default data model is compact.
  return Callee.getValueType() == MVT::i32 ? 6 : 5;
}

/// Return whether this IA-16 call target requires CALL FAR. Code distance is
/// deliberately orthogonal to argument placement and stack cleanup.
static bool isIA16FarCallTarget(
    const TargetLowering::CallLoweringInfo &CLI, SDValue Callee) {
  if (CLI.CallConv == CallingConv::X86_Far16)
    return true;
  return isIA16FarCodeAddressSpace(getIA16CallAddressSpace(CLI, Callee),
                                   CLI.DAG.getDataLayout());
}

/// FARCALL16i contains a 16-bit offset field plus a segment relocation. Retype
/// a direct far symbol before legalization instead of creating an illegal i32
/// TargetGlobalAddress. No address bits are discarded: the segment is carried
/// by the instruction's paired relocation field.
static SDValue lowerIA16DirectFarCallTarget(
    SDValue Callee, const X86Subtarget &Subtarget, SelectionDAG &DAG,
    const SDLoc &DL) {
  const Module &M = *DAG.getMachineFunction().getFunction().getParent();
  const GlobalValue *GV = nullptr;
  if (const auto *GA = dyn_cast<GlobalAddressSDNode>(Callee))
    GV = GA->getGlobal();

  unsigned char TargetFlags =
      Subtarget.classifyGlobalFunctionReference(GV, M);
  if (const auto *GA = dyn_cast<GlobalAddressSDNode>(Callee))
    return DAG.getTargetGlobalAddress(GA->getGlobal(), DL, MVT::i16,
                                      GA->getOffset(), TargetFlags);
  if (const auto *ES = dyn_cast<ExternalSymbolSDNode>(Callee))
    return DAG.getTargetExternalSymbol(ES->getSymbol(), MVT::i16,
                                       TargetFlags);
  llvm_unreachable("direct IA-16 far call must name a symbol");
}

/// The 8086 has no register-indirect far-call encoding. Normalize a packed
/// far pointer or a legacy near pointer into a four-byte, two-byte-aligned near
/// stack object and pass that object's address to FARCALL_MEM. A legacy i16
/// X86_Far16 callee is in the current code segment, matching the near-to-far
/// code-pointer cast contract. The call chain depends on the store, so DAG
/// combining cannot erase or narrow either half.
static SDValue materializeIA16FarCallTargetInMemory(
    SDValue Callee, SDValue &Chain, SelectionDAG &DAG, const SDLoc &DL) {
  if (Callee.getValueType() == MVT::i16) {
    SDValue CS =
        DAG.getCopyFromReg(DAG.getEntryNode(), DL, X86::CS, MVT::i16);
    Callee = DAG.getNode(ISD::BUILD_PAIR, DL, MVT::i32, Callee, CS);
  } else if (Callee.getValueType() != MVT::i32) {
    report_fatal_error(
        "IA-16 far-call target must be an i16 near pointer or i32 far pointer");
  }

  MachineFunction &MF = DAG.getMachineFunction();
  int FI = MF.getFrameInfo().CreateStackObject(4, Align(2), false);
  SDValue Slot = DAG.getFrameIndex(FI, MVT::i16);
  MachinePointerInfo MPI = MachinePointerInfo::getFixedStack(MF, FI);
  Chain = DAG.getStore(Chain, DL, Callee, Slot, MPI, Align(2));
  return Slot;
}
""",
        "X86ISelLoweringCall far-call helpers",
    )

    text = replace_once(
        text,
        """  const auto *CB                        = CLI.CB;

  MachineFunction &MF = DAG.getMachineFunction();
""",
        """  const auto *CB                        = CLI.CB;
  const bool IsFarCall =
      Subtarget.is16Bit() && isIA16FarCallTarget(CLI, Callee);
  const bool IsDirectFarCall =
      IsFarCall && (isa<GlobalAddressSDNode>(Callee) ||
                    isa<ExternalSymbolSDNode>(Callee));
  const bool IsIndirectFarCall = IsFarCall && !IsDirectFarCall;
  const bool NeedsFarCallMemory = IsIndirectFarCall;

  MachineFunction &MF = DAG.getMachineFunction();
""",
        "X86ISelLoweringCall far-call classification",
    )

    text = replace_once(
        text,
        """  } else if (Callee->getOpcode() == ISD::GlobalAddress ||
             Callee->getOpcode() == ISD::ExternalSymbol) {
    // Lower direct calls to global addresses and external symbols. Setting
    // ForCall to true here has the effect of removing WrapperRIP when possible
    // to allow direct calls to be selected without first materializing the
    // address into a register.
    Callee = LowerGlobalOrExternal(Callee, DAG, /*ForCall=*/true, &IsImpCall);
""",
        """  } else if (IsDirectFarCall) {
    // Avoid creating an illegal i32 TargetGlobalAddress for a far code symbol.
    // FARCALL16i carries the offset and segment in separate relocation fields.
    Callee = lowerIA16DirectFarCallTarget(Callee, Subtarget, DAG, dl);
  } else if (Callee->getOpcode() == ISD::GlobalAddress ||
             Callee->getOpcode() == ISD::ExternalSymbol) {
    // Lower direct calls to global addresses and external symbols. Setting
    // ForCall to true here has the effect of removing WrapperRIP when possible
    // to allow direct calls to be selected without first materializing the
    // address into a register.
    Callee = LowerGlobalOrExternal(Callee, DAG, /*ForCall=*/true, &IsImpCall);
""",
        "X86ISelLoweringCall direct far target lowering",
    )

    text = replace_once(
        text,
        """  // Build a sequence of copy-to-reg nodes chained together with token chain
  // and glue operands which copy the outgoing args into registers.
  SDValue InGlue;
""",
        """  // Materialize an indirect m16:16 target before creating the glued
  // outgoing-register copies. This keeps the last CopyToReg adjacent to the
  // call while the call chain still depends on the full-width target store.
  if (NeedsFarCallMemory)
    Callee = materializeIA16FarCallTargetInMemory(Callee, Chain, DAG, dl);

  // Build a sequence of copy-to-reg nodes chained together with token chain
  // and glue operands which copy the outgoing args into registers.
  SDValue InGlue;
""",
        "X86ISelLoweringCall indirect far target materialization",
    )

    text = replace_once(
        text,
        """  } else if (CallConv == CallingConv::X86_Far16) {
    Chain = DAG.getNode(X86ISD::FARCALL, dl, NodeTys, Ops);
  } else {
""",
        """  } else if (NeedsFarCallMemory) {
    Chain = DAG.getNode(X86ISD::FARCALL_MEM, dl, NodeTys, Ops);
  } else if (IsFarCall) {
    Chain = DAG.getNode(X86ISD::FARCALL, dl, NodeTys, Ops);
  } else {
""",
        "X86ISelLoweringCall far-call node dispatch",
    )
    return text


def verify_call_contract(text: str) -> None:
    legacy_type_gate = (
        "IsIndirectFarCall && Callee.getValueType() == MVT::i32"
    )
    if legacy_type_gate in text:
        raise RuntimeError("legacy near-pointer far calls remain unmaterialized")

    legacy = "CallConv == CallingConv::X86_Far16) {\n    Chain = DAG.getNode"
    if legacy in text:
        raise RuntimeError("legacy call-convention-only dispatch remains")

    needles = (
        '#include "X86IA16CallUtils.h"',
        "getIA16CallAddressSpace",
        "isIA16FarCallTarget",
        "if (CLI.CallConv == CallingConv::X86_Far16)",
        "lowerIA16DirectFarCallTarget",
        "materializeIA16FarCallTargetInMemory",
        "DAG.getCopyFromReg(DAG.getEntryNode(), DL, X86::CS, MVT::i16)",
        "DAG.getNode(ISD::BUILD_PAIR, DL, MVT::i32, Callee, CS)",
        "IA-16 far-call target must be an i16 near pointer or i32 far pointer",
        "const bool NeedsFarCallMemory = IsIndirectFarCall;",
        "CreateStackObject(4, Align(2), false)",
        "DAG.getFrameIndex(FI, MVT::i16)",
        "X86ISD::FARCALL_MEM",
        "else if (IsFarCall)",
    )
    for needle in needles:
        if needle not in text:
            raise RuntimeError(f"patched call lowering is missing {needle!r}")
