//===-- M68kClassicPascalReturn.cpp - Classic Pascal returns ------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
///
/// \file
/// Lower native classic Macintosh Pascal direct return values into the
/// caller-owned result item.
///
//===----------------------------------------------------------------------===//

#include "M68kClassicPascalResults.h"
#include "M68kMachineFunction.h"

#include "llvm/CodeGen/MachineFrameInfo.h"
#include "llvm/CodeGen/MachineFunction.h"
#include "llvm/CodeGen/SelectionDAG.h"

using namespace llvm;
using namespace llvm::M68kClassicPascal;

bool M68kTargetLowering::CanLowerReturn(
    CallingConv::ID CCID, MachineFunction &MF, bool IsVarArg,
    const SmallVectorImpl<ISD::OutputArg> &Outs, LLVMContext &Context,
    const Type *RetTy) const {
  if (!isClassicPascalCC(CCID, Subtarget))
    return CanLowerReturnBase(CCID, MF, IsVarArg, Outs, Context, RetTy);
  if (IsVarArg)
    return false;

  // Aggregate source returns deliberately report false here so SelectionDAG
  // represents them with sret. The custom call/formal hooks then map that sret
  // pointer onto the native Pascal result item.
  const ClassicPascalDirectResult Result =
      getClassicPascalDirectResult(RetTy);
  if (Result.isUnsupported()) {
    // Keep unsupported direct values on the scalar path so the custom formal
    // and return hooks diagnose them instead of silently demoting them to sret.
    return RetTy && !RetTy->isAggregateType();
  }
  return hasExpectedDirectResultParts(Result, Outs);
}

SDValue M68kTargetLowering::LowerReturn(
    SDValue Chain, CallingConv::ID CCID, bool IsVarArg,
    const SmallVectorImpl<ISD::OutputArg> &Outs,
    const SmallVectorImpl<SDValue> &OutVals, const SDLoc &DL,
    SelectionDAG &DAG) const {
  if (!isClassicPascalCC(CCID, Subtarget))
    return LowerReturnBase(Chain, CCID, IsVarArg, Outs, OutVals, DL, DAG);

  MachineFunction &MF = DAG.getMachineFunction();
  auto *MFI = MF.getInfo<M68kMachineFunctionInfo>();
  Type *RetTy = MF.getFunction().getReturnType();
  const bool IsAggregateResult = RetTy->isAggregateType();
  const ClassicPascalDirectResult DirectResult =
      IsAggregateResult ? ClassicPascalDirectResult()
                        : getClassicPascalDirectResult(RetTy);

  if (IsVarArg)
    report_fatal_error(
        "classic Macintosh Pascal variadic functions are not supported");
  if (IsAggregateResult) {
    // SelectionDAG has already stored the aggregate through its synthetic sret
    // value before entering this target hook. Validate the native result shape
    // and emit only the Pascal callee-pop return.
    (void)getClassicPascalAggregateResult(RetTy, DAG.getDataLayout());
    if (!Outs.empty() || !OutVals.empty())
      diagnoseUnsupportedClassicPascalAggregateResult();
  } else if (DirectResult.isUnsupported() ||
             !hasExpectedDirectResultParts(DirectResult, Outs) ||
             Outs.size() != OutVals.size()) {
    diagnoseUnsupportedClassicPascalDirectResult();
  }

  if (DirectResult.hasValue()) {
    // Fixed incoming-object offsets exclude the return address. The complete
    // formal-argument byte count therefore names the caller-owned result item.
    const int FI = MF.getFrameInfo().CreateFixedObject(
        DirectResult.SlotBytes, MFI->getArgumentStackSize(),
        /*IsImmutable=*/false, /*IsAliased=*/true);
    SDValue ResultItem =
        DAG.getFrameIndex(FI, getPointerTy(DAG.getDataLayout()));

    if (!DirectResult.Indirect) {
      Chain = DAG.getStore(
          Chain, DL, OutVals.front(), ResultItem,
          MachinePointerInfo::getFixedStack(MF, FI), Align(2));
    } else {
      // Double results receive an address in the four-byte result item. Store
      // both legalized i32 words into that caller-owned eight-byte object.
      SDValue Destination = DAG.getLoad(
          getPointerTy(DAG.getDataLayout()), DL, Chain, ResultItem,
          MachinePointerInfo::getFixedStack(MF, FI), Align(2));
      Chain = Destination.getValue(1);
      for (unsigned I = 0; I != DirectResult.NumParts; ++I) {
        const unsigned Offset = I * 4;
        SDValue PartPtr = Destination;
        if (Offset)
          PartPtr = DAG.getNode(
              ISD::ADD, DL, getPointerTy(DAG.getDataLayout()), PartPtr,
              DAG.getIntPtrConstant(Offset, DL));
        Chain = DAG.getStore(Chain, DL, OutVals[I], PartPtr,
                             MachinePointerInfo(), Align(2));
      }
    }
  }

  SmallVector<SDValue, 2> RetOps;
  RetOps.push_back(Chain);
  RetOps.push_back(
      DAG.getTargetConstant(MFI->getBytesToPopOnReturn(), DL, MVT::i32));
  return DAG.getNode(M68kISD::RET, DL, MVT::Other, RetOps);
}
