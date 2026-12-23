//===----------------------------------------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "M68kSelectionDAGInfo.h"
#include "M68kSubtarget.h"
#include "llvm/CodeGen/SelectionDAG.h"
#include "llvm/CodeGen/TargetLowering.h"

#define GET_SDNODE_DESC
#include "M68kGenSDNodeInfo.inc"

using namespace llvm;

M68kSelectionDAGInfo::M68kSelectionDAGInfo()
    : SelectionDAGGenTargetInfo(M68kGenSDNodeInfo) {}

SDValue M68kSelectionDAGInfo::EmitTargetCodeForMemcpy(
    SelectionDAG &DAG, const SDLoc &DL, SDValue Chain, SDValue Dst,
    SDValue Src, SDValue Size, Align DstAlign, Align SrcAlign,
    bool /*IsVolatile*/, bool AlwaysInline, bool &IsTailCall,
    MachinePointerInfo DstPtrInfo,
    MachinePointerInfo SrcPtrInfo) const {
  bool CanTailCall = IsTailCall;
  IsTailCall = false;
  const M68kSubtarget &Subtarget =
      DAG.getMachineFunction().getSubtarget<M68kSubtarget>();
  // Generic lowering permits a library call for volatile memcpy when it is
  // not forced inline; follow the same policy with NeXT's historical bcopy
  // fallback. This does not promise stronger volatile semantics than the
  // generic memcpy libcall. AlwaysInline forbids calls. All M68k address
  // spaces have the same pointer representation, including bcopy's arguments.
  if (!Subtarget.isOSNextStep() || AlwaysInline)
    return SDValue();

  const TargetLowering &TLI = DAG.getTargetLoweringInfo();
  Type *PointerTy = PointerType::getUnqual(*DAG.getContext());
  Type *SizeTy = DAG.getDataLayout().getIntPtrType(*DAG.getContext());

  // NeXT's implicit block-copy fallback uses bcopy(src, dst, size), unlike
  // memcpy's destination-first argument order.
  TargetLowering::ArgListTy Args;
  Args.emplace_back(Src, PointerTy);
  Args.emplace_back(Dst, PointerTy);
  Args.emplace_back(Size, SizeTy);

  TargetLowering::CallLoweringInfo CLI(DAG);
  CLI.setDebugLoc(DL)
      .setChain(Chain)
      .setCallee(CallingConv::C, Type::getVoidTy(*DAG.getContext()),
                 DAG.getExternalSymbol("bcopy",
                                       TLI.getPointerTy(DAG.getDataLayout())),
                 std::move(Args))
      .setDiscardResult()
      .setTailCall(CanTailCall);

  SDValue Result = TLI.LowerCallTo(CLI).second;
  IsTailCall = CLI.IsTailCall;
  return Result;
}

void M68kSelectionDAGInfo::verifyTargetNode(const SelectionDAG &DAG,
                                            const SDNode *N) const {
  switch (N->getOpcode()) {
  case M68kISD::ADD:
  case M68kISD::SUBX:
    // result #1 must have type i8, but has type i32
    return;
  case M68kISD::SETCC:
    // operand #1 must have type i8, but has type i32
    return;
  }

  SelectionDAGGenTargetInfo::verifyTargetNode(DAG, N);
}

M68kSelectionDAGInfo::~M68kSelectionDAGInfo() = default;
