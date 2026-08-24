#!/usr/bin/env python3
"""Complete IA-16 FARCALL lowering for 32-bit seg:off code pointers."""
from __future__ import annotations

from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def replace_once(path: str, old: str, new: str) -> None:
    target = ROOT / path
    text = target.read_text(encoding="utf-8")
    count = text.count(old)
    if count != 1:
        raise RuntimeError(f"{path}: expected one replacement site, found {count}")
    target.write_text(text.replace(old, new), encoding="utf-8")


replace_once(
    "llvm/lib/Target/X86/X86InstrFragments.td",
    '''def SDT_X86Call   : SDTypeProfile<0, -1, [SDTCisVT<0, iPTR>]>;

''',
    '''def SDT_X86Call   : SDTypeProfile<0, -1, [SDTCisVT<0, iPTR>]>;
// IA-16 far callees may be the legacy near-sized symbolic operand or a full
// 32-bit segment:offset code pointer. Keep this separate from ordinary calls,
// whose operand must remain the target's default pointer type.
def SDT_X86FarCall : SDTypeProfile<0, -1, [SDTCisInt<0>]>;

''',
)

replace_once(
    "llvm/lib/Target/X86/X86InstrFragments.td",
    '''def X86farcall : SDNode<"X86ISD::FARCALL",  SDT_X86Call,
''',
    '''def X86farcall : SDNode<"X86ISD::FARCALL",  SDT_X86FarCall,
''',
)

replace_once(
    "llvm/lib/Target/X86/X86InstrCompiler.td",
    '''def : Pat<(X86farcall (i16 tglobaladdr:$dst)),
          (FARCALL16i tglobaladdr:$dst, 0)>, Requires<[In16BitMode]>;
def : Pat<(X86farcall (i16 texternalsym:$dst)),
          (FARCALL16i texternalsym:$dst, 0)>, Requires<[In16BitMode]>;
''',
    '''def : Pat<(X86farcall (i16 tglobaladdr:$dst)),
          (FARCALL16i tglobaladdr:$dst, 0)>, Requires<[In16BitMode]>;
def : Pat<(X86farcall (i16 texternalsym:$dst)),
          (FARCALL16i texternalsym:$dst, 0)>, Requires<[In16BitMode]>;
// Program-AS1 in medium/large models and explicit far-code AS6 use a full
// 32-bit segment:offset pointer even though the instruction still carries two
// 16-bit immediate fields.
def : Pat<(X86farcall (i32 tglobaladdr:$dst)),
          (FARCALL16i tglobaladdr:$dst, 0)>, Requires<[In16BitMode]>;
def : Pat<(X86farcall (i32 texternalsym:$dst)),
          (FARCALL16i texternalsym:$dst, 0)>, Requires<[In16BitMode]>;
''',
)

replace_once(
    "llvm/lib/Target/X86/X86ISelLoweringCall.cpp",
    '''static bool isIA16FarCall(const TargetLowering::CallLoweringInfo &CLI) {
  if (CLI.CallConv == CallingConv::X86_Far16)
    return true;
  if (!CLI.CB)
    return false;
  unsigned AS =
      CLI.CB->getCalledOperand()->getType()->getPointerAddressSpace();
  return isIA16FarCodeAddressSpace(AS, CLI.DAG.getDataLayout());
}
''',
    '''static bool isIA16FarCall(const TargetLowering::CallLoweringInfo &CLI) {
  if (CLI.CallConv == CallingConv::X86_Far16)
    return true;
  if (!CLI.CB)
    return false;
  unsigned AS =
      CLI.CB->getCalledOperand()->getType()->getPointerAddressSpace();
  return isIA16FarCodeAddressSpace(AS, CLI.DAG.getDataLayout());
}

/// The 8086 has no register-indirect far-call encoding. Materialize an
/// arbitrary 32-bit segment:offset callee in a near stack temporary and use the
/// architectural m16:16 form. The i16 load is intentionally only an address
/// carrier for the existing FARCALL16m folding pattern; the instruction reads
/// both words from the temporary.
static SDValue materializeIA16FarCallTargetInMemory(
    SDValue Callee, SDValue &Chain, SelectionDAG &DAG, const SDLoc &DL) {
  if (Callee.getValueType() != MVT::i32)
    return Callee;

  MachineFunction &MF = DAG.getMachineFunction();
  int FI = MF.getFrameInfo().CreateStackObject(4, Align(2), false);
  SDValue Slot = DAG.getFrameIndex(FI, MVT::i16);
  MachinePointerInfo MPI = MachinePointerInfo::getFixedStack(MF, FI);
  Chain = DAG.getStore(Chain, DL, Callee, Slot, MPI);
  SDValue FoldableLoad = DAG.getLoad(MVT::i16, DL, Chain, Slot, MPI);
  Chain = FoldableLoad.getValue(1);
  return FoldableLoad;
}
''',
)

replace_once(
    "llvm/lib/Target/X86/X86ISelLoweringCall.cpp",
    '''  const auto *CB                        = CLI.CB;
  const bool IsFarCall = Subtarget.is16Bit() && isIA16FarCall(CLI);

  MachineFunction &MF = DAG.getMachineFunction();
''',
    '''  const auto *CB                        = CLI.CB;
  const bool IsFarCall = Subtarget.is16Bit() && isIA16FarCall(CLI);
  const bool IsDirectFarCall =
      IsFarCall && (Callee->getOpcode() == ISD::GlobalAddress ||
                    Callee->getOpcode() == ISD::ExternalSymbol);

  MachineFunction &MF = DAG.getMachineFunction();
''',
)

replace_once(
    "llvm/lib/Target/X86/X86ISelLoweringCall.cpp",
    '''  SmallVector<SDValue, 8> Ops;

  if (!IsSibcall && isTailCall && !IsMustTail) {
''',
    '''  if (IsFarCall && !IsDirectFarCall)
    Callee = materializeIA16FarCallTargetInMemory(Callee, Chain, DAG, dl);

  SmallVector<SDValue, 8> Ops;

  if (!IsSibcall && isTailCall && !IsMustTail) {
''',
)

print("applied IA-16 far-call operand fix")
