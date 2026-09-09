//===-- M68kClassicPascalFormal.cpp - Classic Pascal formals ------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
///
/// \file
/// Lower native classic Macintosh Pascal formal parameters, including Real,
/// Double, and 64-bit integer values with non-scalar native stack shapes.
///
//===----------------------------------------------------------------------===//

#include "M68kClassicPascalResults.h"
#include "M68kMachineFunction.h"

#include "llvm/CodeGen/MachineFrameInfo.h"
#include "llvm/CodeGen/MachineFunction.h"
#include "llvm/CodeGen/SelectionDAG.h"
#include "llvm/IR/Argument.h"

#include <utility>

using namespace llvm;
using namespace llvm::M68kClassicPascal;

#define GET_CALLING_CONV_IMPL
#include "M68kGenCallingConv.inc"

namespace {

struct ClassicPascalFormalPlan {
  unsigned FirstPart = 0;
  unsigned NumParts = 0;
  ClassicPascalFloatingParameter Floating;
  ClassicPascalWideIntegerParameter WideInteger;

  bool isFloating() const { return Floating.isSupported(); }
  bool isWideInteger() const { return WideInteger.isSupported(); }
};

std::pair<SDValue, SDValue> emitClassicPascalRuntimeCall(
    const M68kTargetLowering &TLI, SelectionDAG &DAG, const SDLoc &DL,
    SDValue Chain, const char *Symbol, Type *ReturnTy,
    ArrayRef<SDValue> Values, ArrayRef<Type *> Types) {
  if (Values.size() != Types.size())
    report_fatal_error(
        "classic Macintosh Pascal runtime call metadata is inconsistent");

  TargetLowering::ArgListTy Args;
  Args.reserve(Values.size());
  for (unsigned I = 0; I != Values.size(); ++I)
    Args.emplace_back(Values[I], Types[I]);

  SDValue Callee = DAG.getExternalSymbol(
      Symbol, TLI.getPointerTy(DAG.getDataLayout()));
  TargetLowering::CallLoweringInfo RuntimeCLI(DAG);
  RuntimeCLI.setDebugLoc(DL)
      .setChain(Chain)
      .setCallee(CallingConv::C, ReturnTy, Callee, std::move(Args));
  return TLI.LowerCallTo(RuntimeCLI);
}

ISD::ArgFlagsTy getClassicPascalSyntheticPointerFlags() {
  ISD::ArgFlagsTy Flags;
  Flags.setPointer();
  Flags.setPointerAddrSpace(0);
  Flags.setOrigAlign(Align(2));
  return Flags;
}

ISD::ArgFlagsTy getClassicPascalSyntheticByValFlags(unsigned Size) {
  ISD::ArgFlagsTy Flags = getClassicPascalSyntheticPointerFlags();
  Flags.setByVal();
  Flags.setByValSize(Size);
  Flags.setMemAlign(Align(2));
  return Flags;
}

} // end anonymous namespace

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

  if (!HasSRet &&
      getClassicPascalDirectResult(F.getReturnType()).isUnsupported())
    diagnoseUnsupportedClassicPascalDirectResult();

  const Argument *FirstIRArg = F.arg_empty() ? nullptr : F.getArg(0);
  const bool HasExplicitSRet =
      HasSRet && FirstIRArg && FirstIRArg->hasStructRetAttr();

  SmallVector<const Argument *, 8> SourceArgs;
  bool HasFloatingParameter = false;
  bool HasWideIntegerParameter = false;
  for (const Argument &Arg : F.args()) {
    if (HasExplicitSRet && Arg.getArgNo() == 0)
      continue;
    SourceArgs.push_back(&Arg);
    HasFloatingParameter |= Arg.getType()->isFloatingPointTy();
    HasWideIntegerParameter |= Arg.getType()->isIntegerTy(64);
  }

  // Preserve the generic Pascal path exactly unless an aggregate result or a
  // parameter overlay is required.
  if (!HasSRet && !HasFloatingParameter && !HasWideIntegerParameter)
    return LowerFormalArgumentsBase(Chain, CCID, IsVarArg, Ins, DL, DAG,
                                    InVals);

  ClassicPascalAggregateResult AggregateResult;
  if (HasSRet) {
    rejectAdditionalSRetArguments(Ins);

    // SelectionDAG prepends a synthetic sret value when CanLowerReturn reports
    // false for a source aggregate. That value is present in Ins but not in the
    // Function argument list. Explicit sret IR, by contrast, has both.
    if (!HasExplicitSRet && !F.getReturnType()->isAggregateType())
      diagnoseUnsupportedClassicPascalDirectResult();
    Type *SRetTy = HasExplicitSRet ? FirstIRArg->getParamStructRetType()
                                   : F.getReturnType();
    AggregateResult =
        getClassicPascalAggregateResult(SRetTy, DAG.getDataLayout());
  }

  Type *PointerTy = PointerType::getUnqual(*DAG.getContext());
  SmallVector<ISD::InputArg, 8> PascalIns;
  SmallVector<Type *, 8> ArgTypes;
  SmallVector<ClassicPascalFormalPlan, 8> Plans;

  unsigned InIndex = HasSRet ? 1 : 0;
  for (const Argument *Arg : SourceArgs) {
    const unsigned FirstPart = InIndex;
    while (InIndex != Ins.size() && Ins[InIndex].isOrigArg() &&
           Ins[InIndex].getOrigArgIndex() == Arg->getArgNo())
      ++InIndex;
    const unsigned NumParts = InIndex - FirstPart;
    if (NumParts == 0)
      report_fatal_error(
          "classic Macintosh Pascal formal argument metadata is inconsistent");

    Type *SourceTy = Arg->getType();
    if (SourceTy->isFloatingPointTy()) {
      ClassicPascalFloatingParameter Parameter =
          getClassicPascalFloatingParameter(SourceTy);
      ArrayRef<ISD::InputArg> Parts(&Ins[FirstPart], NumParts);
      if (!Parameter.isSupported() ||
          !hasExpectedFloatingParameterParts(Parameter, Parts))
        diagnoseUnsupportedClassicPascalFloatingParameter();

      PascalIns.emplace_back(getClassicPascalSyntheticPointerFlags(),
                             MVT::i32, MVT::i32, PointerTy,
                             /*Used=*/true, Arg->getArgNo(), 0);
      ArgTypes.push_back(PointerTy);
      Plans.push_back({FirstPart, NumParts, Parameter, {}});
      continue;
    }

    if (SourceTy->isIntegerTy(64)) {
      ClassicPascalWideIntegerParameter Parameter =
          getClassicPascalWideIntegerParameter(SourceTy);
      ArrayRef<ISD::InputArg> Parts(&Ins[FirstPart], NumParts);
      if (!Parameter.isSupported() ||
          !hasExpectedWideIntegerParameterParts(Parameter, Parts))
        diagnoseUnsupportedClassicPascalWideIntegerParameter();

      PascalIns.emplace_back(
          getClassicPascalSyntheticByValFlags(Parameter.ValueBytes), MVT::i32,
          MVT::i32, PointerTy, /*Used=*/true, Arg->getArgNo(), 0);
      ArgTypes.push_back(PointerTy);
      Plans.push_back({FirstPart, NumParts, {}, Parameter});
      continue;
    }

    if (NumParts != 1)
      report_fatal_error(
          "classic Macintosh Pascal split arguments are not supported");
    PascalIns.push_back(Ins[FirstPart]);
    ArgTypes.push_back(SourceTy);
    Plans.push_back({FirstPart, NumParts, {}, {}});
  }

  if (InIndex != Ins.size() || Plans.size() != PascalIns.size())
    report_fatal_error(
        "classic Macintosh Pascal formal argument metadata is inconsistent");

  SmallVector<CCValAssign, 16> ArgLocs;
  M68kCCState CCInfo(ArgTypes, CCID, /*IsVarArg=*/false, MF, ArgLocs,
                     *DAG.getContext());
  CCInfo.AnalyzeFormalArguments(PascalIns, CC_M68k);
  if (ArgLocs.size() != Plans.size())
    report_fatal_error(
        "classic Macintosh Pascal formal assignment is inconsistent");

  MachineFrameInfo &MFI = MF.getFrameInfo();
  auto *MMFI = MF.getInfo<M68kMachineFunctionInfo>();
  const unsigned StackSize = CCInfo.getStackSize();
  MMFI->setBytesToPopOnReturn(StackSize);
  MMFI->setArgumentStackSize(StackSize);

  if (HasSRet) {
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
  }

  for (unsigned I = 0, E = ArgLocs.size(); I != E; ++I) {
    const CCValAssign &VA = ArgLocs[I];
    if (!VA.isMemLoc())
      report_fatal_error(
          "classic Macintosh Pascal arguments must be stack assigned");

    SDValue ArgValue =
        LowerMemArgument(Chain, CCID, PascalIns, DL, DAG, VA, MFI, I);
    const ClassicPascalFormalPlan &Plan = Plans[I];

    if (Plan.isWideInteger()) {
      auto *FrameIndex = cast<FrameIndexSDNode>(ArgValue);
      const int FI = FrameIndex->getIndex();
      for (unsigned Part = 0; Part != Plan.NumParts; ++Part) {
        const unsigned Offset = Part * 4;
        SDValue PartPtr = ArgValue;
        if (Offset)
          PartPtr = DAG.getNode(
              ISD::ADD, DL, getPointerTy(DAG.getDataLayout()), PartPtr,
              DAG.getIntPtrConstant(Offset, DL));
        SDValue LoadedPart = DAG.getLoad(
            Ins[Plan.FirstPart + Part].VT, DL, Chain, PartPtr,
            MachinePointerInfo::getFixedStack(MF, FI, Offset), Align(2));
        InVals.push_back(LoadedPart);
        Chain = LoadedPart.getValue(1);
      }
      continue;
    }

    if (!Plan.isFloating()) {
      if (VA.getLocInfo() == CCValAssign::Indirect)
        ArgValue = DAG.getLoad(VA.getValVT(), DL, Chain, ArgValue,
                               MachinePointerInfo());
      InVals.push_back(ArgValue);
      continue;
    }

    // The native parameter slot contains a pointer to a ten-byte Extended
    // object. Narrow it through the integer-only runtime into one or two i32
    // parts, then return those parts in exactly the order SelectionDAG expects
    // for the source float or double.
    Chain = ArgValue.getValue(1);
    if (Plan.NumParts == 1) {
      SmallVector<SDValue, 1> RuntimeValues{ArgValue};
      SmallVector<Type *, 1> RuntimeTypes{PointerTy};
      auto [Bits, RuntimeChain] = emitClassicPascalRuntimeCall(
          *this, DAG, DL, Chain, Plan.Floating.NarrowingHelper,
          Type::getInt32Ty(*DAG.getContext()), RuntimeValues, RuntimeTypes);
      if (!Bits || Bits.getValueType() != MVT::i32)
        report_fatal_error(
            "classic Macintosh Pascal float conversion returned an "
            "unexpected value");
      InVals.push_back(Bits);
      Chain = RuntimeChain;
      continue;
    }

    if (Plan.NumParts != 2)
      diagnoseUnsupportedClassicPascalFloatingParameter();

    const int BitsFI = MFI.CreateStackObject(
        Plan.Floating.ValueBytes, Align(2), /*isSpillSlot=*/false);
    SDValue HighStorage =
        DAG.getFrameIndex(BitsFI, getPointerTy(DAG.getDataLayout()));
    SDValue LowStorage = DAG.getNode(
        ISD::ADD, DL, getPointerTy(DAG.getDataLayout()), HighStorage,
        DAG.getIntPtrConstant(4, DL));

    SmallVector<SDValue, 3> RuntimeValues{ArgValue, HighStorage, LowStorage};
    SmallVector<Type *, 3> RuntimeTypes{PointerTy, PointerTy, PointerTy};
    auto RuntimeResult = emitClassicPascalRuntimeCall(
        *this, DAG, DL, Chain, Plan.Floating.NarrowingHelper,
        Type::getVoidTy(*DAG.getContext()), RuntimeValues, RuntimeTypes);
    Chain = RuntimeResult.second;

    for (unsigned Part = 0; Part != Plan.NumParts; ++Part) {
      const unsigned Offset = Part * 4;
      SDValue PartPtr = Part == 0 ? HighStorage : LowStorage;
      SDValue LoadedPart = DAG.getLoad(
          Ins[Plan.FirstPart + Part].VT, DL, Chain, PartPtr,
          MachinePointerInfo::getFixedStack(MF, BitsFI, Offset), Align(2));
      InVals.push_back(LoadedPart);
      Chain = LoadedPart.getValue(1);
    }
  }

  return Chain;
}
