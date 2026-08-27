//===-- M68kClassicPascalResults.cpp - Classic Pascal results ------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
///
/// \file
/// This file layers caller-owned classic Macintosh Pascal scalar result slots
/// over the generic M68k SelectionDAG call and return lowering.
///
//===----------------------------------------------------------------------===//

#include "M68kISelLowering.h"
#include "M68kCallingConv.h"
#include "M68kInstrInfo.h"
#include "M68kMachineFunction.h"
#include "M68kSubtarget.h"
#include "M68kTargetMachine.h"

#include "llvm/CodeGen/MachineFrameInfo.h"
#include "llvm/CodeGen/MachineFunction.h"
#include "llvm/CodeGen/MachineRegisterInfo.h"
#include "llvm/CodeGen/SelectionDAG.h"
#include "llvm/IR/DerivedTypes.h"
#include "llvm/IR/GlobalValue.h"
#include "llvm/IR/Module.h"
#include "llvm/Support/ErrorHandling.h"

using namespace llvm;

#include "M68kGenCallingConv.inc"

namespace {

bool isClassicPascalCC(CallingConv::ID CC, const M68kSubtarget &Subtarget) {
  return CC == CallingConv::M68k_RTD && Subtarget.isClassicMacOS();
}

/// Return the caller-owned result slot size, zero for void, or ~0U when the
/// initial scalar ABI cannot represent the source result type.
unsigned getClassicPascalResultSlotSize(const Type *RetTy) {
  if (!RetTy || RetTy->isVoidTy())
    return 0;
  if (RetTy->isPointerTy() || RetTy->isIntegerTy(32))
    return 4;
  if (RetTy->isIntegerTy(8) || RetTy->isIntegerTy(16))
    return 2;
  return ~0U;
}

[[noreturn]] void diagnoseUnsupportedClassicPascalResult() {
  report_fatal_error(
      "classic Macintosh Pascal results currently support only one integer "
      "or pointer value of 8, 16, or 32 bits");
}

} // end anonymous namespace

SDValue M68kTargetLowering::LowerCall(
    TargetLowering::CallLoweringInfo &CLI,
    SmallVectorImpl<SDValue> &InVals) const {
  const bool IsClassicPascal =
      isClassicPascalCC(CLI.CallConv, Subtarget);
  const unsigned ResultBytes =
      IsClassicPascal ? getClassicPascalResultSlotSize(CLI.RetTy) : 0;

  // Preserve the existing path exactly for every non-classic ABI and for
  // classic Pascal procedures that do not return a value.
  if (!IsClassicPascal || ResultBytes == 0)
    return LowerCallBase(CLI, InVals);

  if (ResultBytes == ~0U || CLI.Ins.size() != 1)
    diagnoseUnsupportedClassicPascalResult();
  if (CLI.IsVarArg)
    report_fatal_error(
        "classic Macintosh Pascal variadic functions are not supported");
  if (CLI.CB && CLI.CB->isMustTailCall())
    report_fatal_error(
        "classic Macintosh Pascal calls with result slots do not support "
        "musttail");
  if (!CLI.Outs.empty() && CLI.Outs.front().Flags.isSRet())
    diagnoseUnsupportedClassicPascalResult();

  // A caller-owned result slot prevents a normal sibling/tail call because the
  // caller must regain control to consume and release that slot.
  CLI.IsTailCall = false;

  SelectionDAG &DAG = CLI.DAG;
  const SDLoc &DL = CLI.DL;
  SmallVectorImpl<ISD::OutputArg> &Outs = CLI.Outs;
  SmallVectorImpl<SDValue> &OutVals = CLI.OutVals;
  SDValue Chain = CLI.Chain;
  SDValue Callee = CLI.Callee;
  MachineFunction &MF = DAG.getMachineFunction();

  SmallVector<CCValAssign, 16> ArgLocs;
  SmallVector<Type *, 8> ArgTypes;
  for (const auto &Arg : CLI.getArgs())
    ArgTypes.push_back(Arg.Ty);
  M68kCCState CCInfo(ArgTypes, CLI.CallConv, /*IsVarArg=*/false, MF,
                     ArgLocs, *DAG.getContext());
  CCInfo.AnalyzeCallOperands(Outs, CC_M68k);

  const unsigned ArgumentBytes = CCInfo.getAlignedCallFrameSize();
  const unsigned TotalBytes = ArgumentBytes + ResultBytes;
  Chain = DAG.getCALLSEQ_START(Chain, TotalBytes, 0, DL);

  const M68kRegisterInfo *RegInfo = Subtarget.getRegisterInfo();
  SDValue StackPtr = DAG.getCopyFromReg(
      Chain, DL, RegInfo->getStackRegister(),
      getPointerTy(DAG.getDataLayout()));

  SmallVector<SDValue, 8> MemOpChains;
  for (unsigned I = 0, E = ArgLocs.size(); I != E; ++I) {
    const ISD::ArgFlagsTy Flags = Outs[I].Flags;
    if (Flags.isInAlloca())
      report_fatal_error(
          "classic Macintosh Pascal calls do not support inalloca");

    const CCValAssign &VA = ArgLocs[I];
    if (!VA.isMemLoc())
      report_fatal_error(
          "classic Macintosh Pascal arguments must be stack assigned");

    const EVT LocVT = VA.getLocVT();
    SDValue Arg = OutVals[I];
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
    case CCValAssign::Indirect:
      report_fatal_error(
          "classic Macintosh Pascal indirect argument lowering is not "
          "supported");
    }

    MemOpChains.push_back(
        LowerMemOpCallTo(Chain, StackPtr, Arg, DL, DAG, VA, Flags));
  }

  if (!MemOpChains.empty())
    Chain = DAG.getNode(ISD::TokenFactor, DL, MVT::Other, MemOpChains);

  // The source-level Pascal result precedes the first parameter, so after the
  // left-to-right pushes it occupies the bytes immediately above all formal
  // arguments. Preserve its pre-call address across the call.
  SDValue ResultPtr = DAG.getNode(
      ISD::ADD, DL, getPointerTy(DAG.getDataLayout()), StackPtr,
      DAG.getIntPtrConstant(ArgumentBytes, DL));

  if (Callee->getOpcode() == ISD::GlobalAddress) {
    auto *G = cast<GlobalAddressSDNode>(Callee);
    const GlobalValue *GV = G->getGlobal();
    if (!GV->hasDLLImportStorageClass()) {
      const unsigned char OpFlags =
          Subtarget.classifyGlobalFunctionReference(GV);
      Callee = DAG.getTargetGlobalAddress(
          GV, DL, getPointerTy(DAG.getDataLayout()), G->getOffset(), OpFlags);
      if (OpFlags == M68kII::MO_GOTPCREL) {
        Callee = DAG.getNode(M68kISD::WrapperPC, DL,
                             getPointerTy(DAG.getDataLayout()), Callee);
        Callee = DAG.getLoad(
            getPointerTy(DAG.getDataLayout()), DL, DAG.getEntryNode(), Callee,
            MachinePointerInfo::getGOT(MF));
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
  SDValue InGlue = Chain.getValue(1);

  // The callee removes only its formal parameters. CALLSEQ_END releases the
  // remaining caller-owned result slot after the call; ResultPtr still names
  // the bytes and the chain ensures they are consumed before reuse.
  Chain = DAG.getCALLSEQ_END(Chain, TotalBytes, ArgumentBytes, InGlue, DL);

  SDValue Result = DAG.getLoad(
      CLI.Ins.front().VT, DL, Chain, ResultPtr,
      MachinePointerInfo::getStack(MF, ArgumentBytes));
  InVals.push_back(Result);
  return Result.getValue(1);
}

SDValue M68kTargetLowering::LowerFormalArguments(
    SDValue Chain, CallingConv::ID CCID, bool IsVarArg,
    const SmallVectorImpl<ISD::InputArg> &Ins, const SDLoc &DL,
    SelectionDAG &DAG, SmallVectorImpl<SDValue> &InVals) const {
  if (isClassicPascalCC(CCID, Subtarget)) {
    if (IsVarArg)
      report_fatal_error(
          "classic Macintosh Pascal variadic functions are not supported");
    if (getClassicPascalResultSlotSize(
            DAG.getMachineFunction().getFunction().getReturnType()) == ~0U)
      diagnoseUnsupportedClassicPascalResult();
  }
  return LowerFormalArgumentsBase(Chain, CCID, IsVarArg, Ins, DL, DAG,
                                  InVals);
}

bool M68kTargetLowering::CanLowerReturn(
    CallingConv::ID CCID, MachineFunction &MF, bool IsVarArg,
    const SmallVectorImpl<ISD::OutputArg> &Outs, LLVMContext &Context,
    const Type *RetTy) const {
  if (!isClassicPascalCC(CCID, Subtarget))
    return CanLowerReturnBase(CCID, MF, IsVarArg, Outs, Context, RetTy);
  if (IsVarArg)
    return false;

  const unsigned ResultBytes = getClassicPascalResultSlotSize(RetTy);
  return ResultBytes != ~0U &&
         ((ResultBytes == 0 && Outs.empty()) ||
          (ResultBytes != 0 && Outs.size() == 1));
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
  const unsigned ResultBytes =
      getClassicPascalResultSlotSize(MF.getFunction().getReturnType());

  if (IsVarArg)
    report_fatal_error(
        "classic Macintosh Pascal variadic functions are not supported");
  if (ResultBytes == ~0U ||
      (ResultBytes == 0 ? !Outs.empty() || !OutVals.empty()
                        : Outs.size() != 1 || OutVals.size() != 1))
    diagnoseUnsupportedClassicPascalResult();

  if (ResultBytes) {
    // Fixed incoming-object offsets exclude the return address. The complete
    // formal-argument byte count therefore names the caller-owned result slot.
    const int FI = MF.getFrameInfo().CreateFixedObject(
        ResultBytes, MFI->getArgumentStackSize(), /*IsImmutable=*/false,
        /*IsAliased=*/true);
    SDValue ResultPtr =
        DAG.getFrameIndex(FI, getPointerTy(DAG.getDataLayout()));
    Chain = DAG.getStore(
        Chain, DL, OutVals.front(), ResultPtr,
        MachinePointerInfo::getFixedStack(MF, FI));
  }

  SmallVector<SDValue, 2> RetOps;
  RetOps.push_back(Chain);
  RetOps.push_back(
      DAG.getTargetConstant(MFI->getBytesToPopOnReturn(), DL, MVT::i32));
  return DAG.getNode(M68kISD::RET, DL, MVT::Other, RetOps);
}
