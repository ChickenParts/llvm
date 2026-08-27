//===-- M68kClassicPascalFormal.cpp - Classic Pascal formals ------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
///
/// \file
/// Lower native classic Macintosh Pascal formal parameters and aggregate
/// result destinations.
///
//===----------------------------------------------------------------------===//

#include "M68kClassicPascalResults.h"
#include "M68kMachineFunction.h"

#include "llvm/CodeGen/MachineFrameInfo.h"
#include "llvm/CodeGen/MachineFunction.h"
#include "llvm/CodeGen/SelectionDAG.h"
#include "llvm/IR/Argument.h"

using namespace llvm;
using namespace llvm::M68kClassicPascal;

#include "M68kGenCallingConv.inc"

SDValue M68kTargetLowering::LowerFormalArguments(
    SDValue Chain, CallingConv::ID CCID, bool IsVarArg,
    const SmallVectorImpl<ISD::InputArg> &Ins, const SDLoc &DL,
    SelectionDAG &DAG, SmallVectorImpl<SDValue> &InVals) const {
  if (!isClassicPascalCC(CCID, Subtarget))
    return LowerFormalArgumentsBase(Chain, CCID, IsVarArg, Ins, DL, DAG,
                                    InVals);

  if (IsVarArg)
    report_fatal_error(
        "classic Macintosh Pascal variadic functions are not supported");

  MachineFunction &MF = DAG.getMachineFunction();
  Function &F = MF.getFunction();
  const bool HasSRet = !Ins.empty() && Ins.front().Flags.isSRet();

  if (!HasSRet) {
    if (getClassicPascalDirectResult(F.getReturnType()).isUnsupported())
      diagnoseUnsupportedClassicPascalDirectResult();
    return LowerFormalArgumentsBase(Chain, CCID, IsVarArg, Ins, DL, DAG,
                                    InVals);
  }

  rejectAdditionalSRetArguments(Ins);
  const Argument *FirstIRArg = F.arg_empty() ? nullptr : F.getArg(0);
  const bool HasExplicitSRet =
      FirstIRArg && FirstIRArg->hasStructRetAttr();

  // SelectionDAG prepends a synthetic sret value when CanLowerReturn reports
  // false for a source aggregate. That value is present in Ins but not in the
  // Function argument list. Explicit sret IR, by contrast, has both.
  if (!HasExplicitSRet && !F.getReturnType()->isAggregateType())
    diagnoseUnsupportedClassicPascalDirectResult();
  Type *SRetTy = HasExplicitSRet ? FirstIRArg->getParamStructRetType()
                                 : F.getReturnType();
  ClassicPascalAggregateResult AggregateResult =
      getClassicPascalAggregateResult(SRetTy, DAG.getDataLayout());

  // As in LowerCall, keep LLVM's hidden sret pointer out of the formal Pascal
  // parameter area. Analyze only the source-level parameters.
  SmallVector<ISD::InputArg, 8> PascalIns;
  PascalIns.append(Ins.begin() + 1, Ins.end());

  SmallVector<Type *, 8> ArgTypes;
  for (Argument &Arg : F.args()) {
    if (HasExplicitSRet && Arg.getArgNo() == 0)
      continue;
    ArgTypes.push_back(Arg.getType());
  }

  if (ArgTypes.size() != PascalIns.size())
    report_fatal_error(
        "classic Macintosh Pascal split arguments are not supported");

  SmallVector<CCValAssign, 16> ArgLocs;
  M68kCCState CCInfo(ArgTypes, CCID, /*IsVarArg=*/false, MF, ArgLocs,
                     *DAG.getContext());
  CCInfo.AnalyzeFormalArguments(PascalIns, CC_M68k);

  MachineFrameInfo &MFI = MF.getFrameInfo();
  auto *MMFI = MF.getInfo<M68kMachineFunctionInfo>();
  const unsigned StackSize = CCInfo.getStackSize();

  // Fixed-object offsets exclude the return address. The result item follows
  // the complete formal-parameter area and is never included in callee pop.
  const int ResultFI = MFI.CreateFixedObject(
      AggregateResult.SlotBytes, StackSize, /*IsImmutable=*/false,
      /*IsAliased=*/true);
  SDValue ResultItem =
      DAG.getFrameIndex(ResultFI, getPointerTy(DAG.getDataLayout()));

  SDValue SRetValue;
  if (AggregateResult.isInline()) {
    // The function body writes directly into the inline result item.
    SRetValue = ResultItem;
  } else {
    // Larger values receive the caller destination pointer stored in the
    // four-byte result item.
    SRetValue = DAG.getLoad(
        getPointerTy(DAG.getDataLayout()), DL, Chain, ResultItem,
        MachinePointerInfo::getFixedStack(MF, ResultFI), Align(2));
  }
  InVals.push_back(SRetValue);

  for (unsigned I = 0, E = ArgLocs.size(); I != E; ++I) {
    const unsigned OriginalIndex = I + 1;
    const CCValAssign &VA = ArgLocs[I];
    if (!VA.isMemLoc())
      report_fatal_error(
          "classic Macintosh Pascal arguments must be stack assigned");

    SDValue ArgValue =
        LowerMemArgument(Chain, CCID, Ins, DL, DAG, VA, MFI, OriginalIndex);

    if (VA.getLocInfo() == CCValAssign::Indirect)
      ArgValue = DAG.getLoad(VA.getValVT(), DL, Chain, ArgValue,
                             MachinePointerInfo());

    InVals.push_back(ArgValue);
  }

  MMFI->setBytesToPopOnReturn(StackSize);
  MMFI->setArgumentStackSize(StackSize);
  return Chain;
}
