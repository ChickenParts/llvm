//===-- M68kClassicPascalResults.cpp - Classic Pascal calls --------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
///
/// \file
/// Lower native classic Macintosh Pascal calls with caller-owned scalar,
/// floating-point, and aggregate result items plus custom parameter storage.
///
//===----------------------------------------------------------------------===//

#include "M68kClassicPascalResults.h"
#include "M68kInstrInfo.h"
#include "M68kMachineFunction.h"
#include "M68kTargetMachine.h"

#include "llvm/CodeGen/MachineFrameInfo.h"
#include "llvm/CodeGen/MachineFunction.h"
#include "llvm/CodeGen/MachineRegisterInfo.h"
#include "llvm/CodeGen/SelectionDAG.h"
#include "llvm/IR/GlobalValue.h"
#include "llvm/IR/Module.h"

#include <optional>
#include <utility>

using namespace llvm;
using namespace llvm::M68kClassicPascal;

#define GET_CALLING_CONV_IMPL
#include "M68kGenCallingConv.inc"

namespace {

SDValue emitClassicPascalRuntimeCall(
    const M68kTargetLowering &TLI, SelectionDAG &DAG, const SDLoc &DL,
    SDValue Chain, const char *Symbol, ArrayRef<SDValue> Values,
    ArrayRef<Type *> Types) {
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
      .setCallee(CallingConv::C, Type::getVoidTy(*DAG.getContext()), Callee,
                 std::move(Args));
  return TLI.LowerCallTo(RuntimeCLI).second;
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

SDValue M68kTargetLowering::LowerCall(
    TargetLowering::CallLoweringInfo &CLI,
    SmallVectorImpl<SDValue> &InVals) const {
  const bool IsClassicPascal =
      isClassicPascalCC(CLI.CallConv, Subtarget);
  if (!IsClassicPascal)
    return LowerCallBase(CLI, InVals);

  SelectionDAG &DAG = CLI.DAG;
  const SDLoc &DL = CLI.DL;
  SmallVectorImpl<ISD::OutputArg> &Outs = CLI.Outs;
  SmallVectorImpl<SDValue> &OutVals = CLI.OutVals;
  TargetLowering::ArgListTy &Args = CLI.getArgs();

  const bool HasSRet = !Outs.empty() && Outs.front().Flags.isSRet();
  const unsigned FirstFormal = HasSRet ? 1 : 0;
  const ClassicPascalDirectResult DirectResult =
      HasSRet ? ClassicPascalDirectResult()
              : getClassicPascalDirectResult(CLI.RetTy);
  ClassicPascalAggregateResult AggregateResult;
  if (HasSRet) {
    rejectAdditionalSRetArguments(Outs);
    if (!CLI.RetTy || !CLI.RetTy->isVoidTy() || !CLI.Ins.empty() ||
        Outs.size() != OutVals.size())
      diagnoseUnsupportedClassicPascalAggregateResult();
    AggregateResult = getClassicPascalAggregateResult(
        getClassicPascalCallSRetType(CLI), DAG.getDataLayout());
  }

  const unsigned ResultBytes =
      HasSRet ? AggregateResult.SlotBytes : DirectResult.SlotBytes;

  bool HasFloatingParameter = false;
  bool HasWideIntegerParameter = false;
  for (unsigned I = FirstFormal, E = Args.size(); I != E; ++I) {
    Type *SourceTy = Args[I].OrigTy;
    HasFloatingParameter |= SourceTy && SourceTy->isFloatingPointTy();
    HasWideIntegerParameter |= SourceTy && SourceTy->isIntegerTy(64);
  }

  // Preserve the established path exactly when neither a caller-owned result
  // nor a parameter overlay is needed.
  if (ResultBytes == 0 && !HasFloatingParameter &&
      !HasWideIntegerParameter)
    return LowerCallBase(CLI, InVals);

  if (!HasSRet &&
      (DirectResult.isUnsupported() ||
       !hasExpectedDirectResultParts(DirectResult, CLI.Ins)))
    diagnoseUnsupportedClassicPascalDirectResult();
  if (CLI.IsVarArg)
    report_fatal_error(
        "classic Macintosh Pascal variadic functions are not supported");
  if (CLI.CB && CLI.CB->isMustTailCall()) {
    if (ResultBytes != 0)
      report_fatal_error(
          "classic Macintosh Pascal calls with result slots do not support "
          "musttail");
    if (HasFloatingParameter)
      report_fatal_error(
          "classic Macintosh Pascal calls with floating parameters do not "
          "support musttail");
    report_fatal_error(
        "classic Macintosh Pascal calls with 64-bit integer parameters do "
        "not support musttail");
  }
  if (Outs.size() != OutVals.size())
    report_fatal_error(
        "classic Macintosh Pascal call argument metadata is inconsistent");

  // Result items and caller-owned parameter temporaries require the caller to
  // regain control after the native call.
  CLI.IsTailCall = false;

  SDValue Chain = CLI.Chain;
  SDValue Callee = CLI.Callee;
  MachineFunction &MF = DAG.getMachineFunction();
  Type *PointerTy = PointerType::getUnqual(*DAG.getContext());
  Type *I32Ty = Type::getInt32Ty(*DAG.getContext());

  // Collapse legalized source values that have a distinct native Pascal shape
  // before asking M68kCCState to assign the actual parameter area. Real and
  // Double become pointers to caller-owned ten-byte SANE Extended objects; a
  // 64-bit integer becomes one exact eight-byte by-value item.
  SmallVector<ISD::OutputArg, 8> PascalOuts;
  SmallVector<SDValue, 8> PascalOutVals;
  SmallVector<Type *, 8> ArgTypes;
  unsigned OutIndex = FirstFormal;
  if (HasSRet &&
      (Outs.empty() || !Outs.front().Flags.isSRet() ||
       Outs.front().OrigArgIndex != 0))
    report_fatal_error(
        "classic Macintosh Pascal sret metadata is inconsistent");

  for (unsigned ArgIndex = FirstFormal, E = Args.size(); ArgIndex != E;
       ++ArgIndex) {
    const unsigned FirstPart = OutIndex;
    while (OutIndex != Outs.size() &&
           Outs[OutIndex].OrigArgIndex == ArgIndex)
      ++OutIndex;
    const unsigned NumParts = OutIndex - FirstPart;
    if (NumParts == 0)
      report_fatal_error(
          "classic Macintosh Pascal call argument metadata is inconsistent");

    Type *SourceTy = Args[ArgIndex].OrigTy;
    if (SourceTy && SourceTy->isFloatingPointTy()) {
      const ClassicPascalFloatingParameter Parameter =
          getClassicPascalFloatingParameter(SourceTy);
      ArrayRef<ISD::OutputArg> Parts(&Outs[FirstPart], NumParts);
      if (!Parameter.isSupported() ||
          !hasExpectedFloatingParameterParts(Parameter, Parts))
        diagnoseUnsupportedClassicPascalFloatingParameter();

      const int FI = MF.getFrameInfo().CreateStackObject(
          10, Align(2), /*isSpillSlot=*/false);
      SDValue ExtendedStorage =
          DAG.getFrameIndex(FI, getPointerTy(DAG.getDataLayout()));

      SmallVector<SDValue, 3> RuntimeValues;
      SmallVector<Type *, 3> RuntimeTypes;
      RuntimeValues.push_back(ExtendedStorage);
      RuntimeTypes.push_back(PointerTy);
      for (unsigned I = 0; I != NumParts; ++I) {
        RuntimeValues.push_back(OutVals[FirstPart + I]);
        RuntimeTypes.push_back(I32Ty);
      }
      Chain = emitClassicPascalRuntimeCall(
          *this, DAG, DL, Chain, Parameter.WideningHelper, RuntimeValues,
          RuntimeTypes);

      PascalOuts.emplace_back(getClassicPascalSyntheticPointerFlags(),
                              MVT::i32, MVT::i32, PointerTy, ArgIndex, 0);
      PascalOutVals.push_back(ExtendedStorage);
      ArgTypes.push_back(PointerTy);
      continue;
    }

    if (SourceTy && SourceTy->isIntegerTy(64)) {
      const ClassicPascalWideIntegerParameter Parameter =
          getClassicPascalWideIntegerParameter(SourceTy);
      ArrayRef<ISD::OutputArg> Parts(&Outs[FirstPart], NumParts);
      if (!Parameter.isSupported() ||
          !hasExpectedWideIntegerParameterParts(Parameter, Parts))
        diagnoseUnsupportedClassicPascalWideIntegerParameter();

      const int FI = MF.getFrameInfo().CreateStackObject(
          Parameter.ValueBytes, Align(2), /*isSpillSlot=*/false);
      SDValue WideStorage =
          DAG.getFrameIndex(FI, getPointerTy(DAG.getDataLayout()));
      for (unsigned Part = 0; Part != NumParts; ++Part) {
        const unsigned Offset = Part * 4;
        SDValue PartPtr = WideStorage;
        if (Offset)
          PartPtr = DAG.getNode(
              ISD::ADD, DL, getPointerTy(DAG.getDataLayout()), PartPtr,
              DAG.getIntPtrConstant(Offset, DL));
        Chain = DAG.getStore(
            Chain, DL, OutVals[FirstPart + Part], PartPtr,
            MachinePointerInfo::getFixedStack(MF, FI, Offset), Align(2));
      }

      PascalOuts.emplace_back(
          getClassicPascalSyntheticByValFlags(Parameter.ValueBytes), MVT::i32,
          MVT::i32, PointerTy, ArgIndex, 0);
      PascalOutVals.push_back(WideStorage);
      ArgTypes.push_back(PointerTy);
      continue;
    }

    if (NumParts != 1)
      report_fatal_error(
          "classic Macintosh Pascal split arguments are not supported");
    PascalOuts.push_back(Outs[FirstPart]);
    PascalOutVals.push_back(OutVals[FirstPart]);
    ArgTypes.push_back(Args[ArgIndex].Ty);
  }

  if (OutIndex != Outs.size() || PascalOuts.size() != PascalOutVals.size())
    report_fatal_error(
        "classic Macintosh Pascal call argument metadata is inconsistent");

  SmallVector<CCValAssign, 16> ArgLocs;
  M68kCCState CCInfo(ArgTypes, CLI.CallConv, /*IsVarArg=*/false, MF,
                     ArgLocs, *DAG.getContext());
  CCInfo.AnalyzeCallOperands(PascalOuts, CC_M68k);
  if (ArgLocs.size() != PascalOuts.size())
    report_fatal_error(
        "classic Macintosh Pascal call argument assignment is inconsistent");

  const unsigned ArgumentBytes = CCInfo.getAlignedCallFrameSize();
  const unsigned TotalBytes = ArgumentBytes + ResultBytes;

  SDValue IndirectDirectResultStorage;
  std::optional<int> IndirectDirectResultFI;
  if (!HasSRet && DirectResult.Indirect) {
    const int FI = MF.getFrameInfo().CreateStackObject(
        DirectResult.ValueBytes, Align(2), /*isSpillSlot=*/false);
    IndirectDirectResultFI = FI;
    IndirectDirectResultStorage =
        DAG.getFrameIndex(FI, getPointerTy(DAG.getDataLayout()));
  }

  Chain = DAG.getCALLSEQ_START(Chain, TotalBytes, 0, DL);

  const M68kRegisterInfo *RegInfo = Subtarget.getRegisterInfo();
  SDValue StackPtr = DAG.getCopyFromReg(
      Chain, DL, RegInfo->getStackRegister(),
      getPointerTy(DAG.getDataLayout()));
  // Capture the call-frame base before the call even when there are no source
  // arguments whose stores would otherwise carry this dependency.
  Chain = StackPtr.getValue(1);

  // The source-level Pascal result precedes the first parameter, so after the
  // left-to-right pushes it occupies the bytes immediately above all formal
  // arguments. Preserve its pre-call address across the call.
  SDValue ResultPtr = DAG.getNode(
      ISD::ADD, DL, getPointerTy(DAG.getDataLayout()), StackPtr,
      DAG.getIntPtrConstant(ArgumentBytes, DL));

  SDValue SRetDestination = HasSRet ? OutVals.front() : SDValue();
  SmallVector<SDValue, 8> MemOpChains;

  if (HasSRet && !AggregateResult.isInline()) {
    // Results larger than four bytes use a four-byte result item containing
    // the caller's destination pointer.
    MemOpChains.push_back(DAG.getStore(
        Chain, DL, SRetDestination, ResultPtr,
        MachinePointerInfo::getStack(MF, ArgumentBytes), Align(2)));
  } else if (!HasSRet && DirectResult.Indirect) {
    // Double results use the same pointer-item shape as other values larger
    // than four bytes. The temporary is an ordinary caller frame object, not
    // part of the transient call sequence.
    MemOpChains.push_back(DAG.getStore(
        Chain, DL, IndirectDirectResultStorage, ResultPtr,
        MachinePointerInfo::getStack(MF, ArgumentBytes), Align(2)));
  }

  for (unsigned I = 0, E = ArgLocs.size(); I != E; ++I) {
    ISD::ArgFlagsTy Flags = PascalOuts[I].Flags;
    if (Flags.isInAlloca())
      report_fatal_error(
          "classic Macintosh Pascal calls do not support inalloca");

    const CCValAssign &VA = ArgLocs[I];
    if (!VA.isMemLoc())
      report_fatal_error(
          "classic Macintosh Pascal arguments must be stack assigned");

    const EVT LocVT = VA.getLocVT();
    SDValue Arg = PascalOutVals[I];
    switch (VA.getLocInfo()) {
    default:
      llvm_unreachable("unknown classic Pascal argument location info");
    case CCValAssign::Full:
      break;
    case CCValAssign::SExt:
      Arg = DAG.getNode(ISD::SIGN_EXTEND, DL, LocVT, Arg);
      break;
    case CCValAssign::ZExt:
      Arg = DAG.getNode(ISD::ZERO_EXTEND, DL, LocVT, Arg);
      break;
    case CCValAssign::AExt:
      Arg = DAG.getNode(ISD::ANY_EXTEND, DL, LocVT, Arg);
      break;
    case CCValAssign::BCvt:
      Arg = DAG.getBitcast(LocVT, Arg);
      break;
    case CCValAssign::Indirect: {
      SDValue SpillSlot = DAG.CreateStackTemporary(VA.getValVT());
      int FI = cast<FrameIndexSDNode>(SpillSlot)->getIndex();
      Chain = DAG.getStore(
          Chain, DL, Arg, SpillSlot,
          MachinePointerInfo::getFixedStack(DAG.getMachineFunction(), FI));
      Arg = SpillSlot;
      break;
    }
    }

    MemOpChains.push_back(
        LowerMemOpCallTo(Chain, StackPtr, Arg, DL, DAG, VA, Flags));
  }

  if (!MemOpChains.empty())
    Chain = DAG.getNode(ISD::TokenFactor, DL, MVT::Other, MemOpChains);

  if (Callee->getOpcode() == ISD::GlobalAddress) {
    auto *G = cast<GlobalAddressSDNode>(Callee);
    const GlobalValue *GV = G->getGlobal();
    if (!GV->hasDLLImportStorageClass()) {
      const unsigned char OpFlags =
          Subtarget.classifyGlobalFunctionReference(GV);
      const int64_t Offset = G->getOffset();
      const bool LoadELFGOT =
          Subtarget.isTargetELF() && OpFlags == M68kII::MO_GOTPCREL;
      Callee = DAG.getTargetGlobalAddress(
          GV, DL, getPointerTy(DAG.getDataLayout()), LoadELFGOT ? 0 : Offset,
          OpFlags);
      if (OpFlags == M68kII::MO_GOTPCREL) {
        Callee = DAG.getNode(M68kISD::WrapperPC, DL,
                             getPointerTy(DAG.getDataLayout()), Callee);
        Callee = DAG.getLoad(
            getPointerTy(DAG.getDataLayout()), DL, DAG.getEntryNode(), Callee,
            MachinePointerInfo::getGOT(MF));
        if (LoadELFGOT && Offset) {
          auto PtrVT = getPointerTy(DAG.getDataLayout());
          Callee = DAG.getNode(ISD::ADD, DL, PtrVT, Callee,
                               DAG.getConstant(Offset, DL, PtrVT));
        }
      }
    }
  } else if (auto *S = dyn_cast<ExternalSymbolSDNode>(Callee)) {
    const Module *Mod = MF.getFunction().getParent();
    const unsigned char OpFlags =
        Subtarget.classifyGlobalFunctionReference(nullptr, *Mod);
    Callee = DAG.getTargetExternalSymbol(
        S->getSymbol(), getPointerTy(DAG.getDataLayout()), OpFlags);
  }

  SmallVector<SDValue, 4> Ops;
  Ops.push_back(Chain);
  Ops.push_back(Callee);

  const uint32_t *Mask =
      RegInfo->getCallPreservedMask(MF, CLI.CallConv);
  assert(Mask && "missing classic Pascal call-preserved mask");
  Ops.push_back(DAG.getRegisterMask(Mask));

  Chain = DAG.getNode(M68kISD::CALL, DL, {MVT::Other, MVT::Glue}, Ops);

  // Consume the caller-owned result before CALLSEQ_END releases its stack
  // storage. The end node intentionally is not glued directly to the call so
  // the loads or inline copy remain between the call and final adjustment.
  if (HasSRet) {
    if (AggregateResult.isInline()) {
      // For one- through four-byte aggregates the result item contains the
      // value itself. LLVM's sret destination is separate, so copy only the
      // actual object bytes out of the word-rounded item.
      SDValue SizeNode =
          DAG.getConstant(AggregateResult.ValueBytes, DL, MVT::i32);
      Chain = DAG.getMemcpy(
          Chain, DL, SRetDestination, ResultPtr, SizeNode, Align(1), Align(1),
          /*isVolatile=*/false, /*AlwaysInline=*/true,
          /*CI=*/nullptr, std::nullopt, MachinePointerInfo(),
          MachinePointerInfo::getStack(MF, ArgumentBytes));
    }
  } else if (DirectResult.Indirect) {
    assert(IndirectDirectResultFI &&
           "missing classic Pascal indirect direct-result storage");

    // M68k legalizes a double into two i32 call-result parts. Read the native
    // big-endian words in address order; TargetLowering::LowerCallTo rejoins
    // them into the source double after this hook returns.
    for (unsigned I = 0; I != DirectResult.NumParts; ++I) {
      const unsigned Offset = I * 4;
      SDValue PartPtr = IndirectDirectResultStorage;
      if (Offset)
        PartPtr = DAG.getNode(
            ISD::ADD, DL, getPointerTy(DAG.getDataLayout()), PartPtr,
            DAG.getIntPtrConstant(Offset, DL));
      SDValue Part = DAG.getLoad(
          CLI.Ins[I].VT, DL, Chain, PartPtr,
          MachinePointerInfo::getFixedStack(
              MF, *IndirectDirectResultFI, Offset),
          Align(2));
      InVals.push_back(Part);
      Chain = Part.getValue(1);
    }
  } else if (DirectResult.hasValue()) {
    SDValue Result = DAG.getLoad(
        CLI.Ins.front().VT, DL, Chain, ResultPtr,
        MachinePointerInfo::getStack(MF, ArgumentBytes), Align(2));
    InVals.push_back(Result);
    Chain = Result.getValue(1);
  }

  // The callee removed the formal parameters. Release the remaining native
  // Pascal result item only after its contents have been consumed.
  return DAG.getCALLSEQ_END(Chain, TotalBytes, ArgumentBytes, SDValue(), DL);
}
