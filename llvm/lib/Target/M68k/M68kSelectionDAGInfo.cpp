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
    bool /*IsVolatile*/, bool AlwaysInline, MachinePointerInfo DstPtrInfo,
    MachinePointerInfo SrcPtrInfo) const {
  const M68kSubtarget &Subtarget =
      DAG.getMachineFunction().getSubtarget<M68kSubtarget>();
  // Generic lowering permits a library call for volatile memcpy when it is
  // not forced inline; follow the same policy with NeXT's historical bcopy
  // fallback. This does not promise stronger volatile semantics than the
  // generic memcpy libcall. AlwaysInline forbids calls. bcopy's ordinary
  // pointer arguments cannot represent a non-default address space, so leave
  // those cases to generic lowering's address-space validation.
  if (!Subtarget.isOSNextStep() || AlwaysInline ||
      DstPtrInfo.getAddrSpace() != 0 || SrcPtrInfo.getAddrSpace() != 0)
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
      .setDiscardResult();

  return TLI.LowerCallTo(CLI).second;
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
