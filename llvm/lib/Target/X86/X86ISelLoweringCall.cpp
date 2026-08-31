//===- llvm/lib/Target/X86/X86ISelCallLowering.cpp - Call lowering --------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
/// \file
/// This file implements the lowering of LLVM calls to DAG nodes.
//
//===----------------------------------------------------------------------===//

#include "MCTargetDesc/X86MCAsmInfo.h"
#include "X86.h"
#include "X86CallingConv.h"
#include "X86FrameLowering.h"
#include "X86IA16CallUtils.h"
#include "X86ISelLowering.h"
#include "X86InstrBuilder.h"
#include "X86MachineFunctionInfo.h"
#include "X86TargetMachine.h"
#include "llvm/ADT/Statistic.h"
#include "llvm/Analysis/ObjCARCUtil.h"
#include "llvm/CodeGen/MachineJumpTableInfo.h"
#include "llvm/CodeGen/MachineModuleInfo.h"
#include "llvm/CodeGen/WinEHFuncInfo.h"
#include "llvm/IR/DiagnosticInfo.h"
#include "llvm/IR/IRBuilder.h"
#include "llvm/IR/Module.h"
#include "llvm/Transforms/CFGuard.h"

#define DEBUG_TYPE "x86-isel"

using namespace llvm;

STATISTIC(NumTailCalls, "Number of tail calls");

/// Call this when the user attempts to do something unsupported, like
/// returning a double without SSE2 enabled on x86_64. This is not fatal, unlike
/// report_fatal_error, so calling code should attempt to recover without
/// crashing.
static void errorUnsupported(SelectionDAG &DAG, const SDLoc &dl,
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

/// Returns true if a CC can dynamically exclude a register from the list of
/// callee-saved-registers (TargetRegistryInfo::getCalleeSavedRegs()) based on
/// the return registers.
static bool shouldDisableRetRegFromCSR(CallingConv::ID CC) {
  switch (CC) {
  default:
    return false;
  case CallingConv::X86_RegCall:
  case CallingConv::PreserveMost:
  case CallingConv::PreserveAll:
    return true;
  }
}

/// Returns true if a CC can dynamically exclude a register from the list of
/// callee-saved-registers (TargetRegistryInfo::getCalleeSavedRegs()) based on
/// the parameters.
static bool shouldDisableArgRegFromCSR(CallingConv::ID CC) {
  if (SrcOffset == DstOffset)
    return NoCopy;
  else
    return CopyViaTemp;
}

SDValue
X86TargetLowering::LowerCall(TargetLowering::CallLoweringInfo &CLI,
                             SmallVectorImpl<SDValue> &InVals) const {
  SelectionDAG &DAG                     = CLI.DAG;
  SDLoc &dl                             = CLI.DL;
  SmallVectorImpl<ISD::OutputArg> &Outs = CLI.Outs;
  SmallVectorImpl<SDValue> &OutVals     = CLI.OutVals;
  SmallVectorImpl<ISD::InputArg> &Ins   = CLI.Ins;
  SDValue Chain                         = CLI.Chain;
  SDValue Callee                        = CLI.Callee;
  CallingConv::ID CallConv              = CLI.CallConv;
  bool &isTailCall                      = CLI.IsTailCall;
  bool isVarArg                         = CLI.IsVarArg;
  const auto *CB                        = CLI.CB;
  const bool IsFarCall =
      Subtarget.is16Bit() && isIA16FarCallTarget(CLI, Callee);
  const bool IsDirectFarCall =
      IsFarCall && (isa<GlobalAddressSDNode>(Callee) ||
                    isa<ExternalSymbolSDNode>(Callee));
  const bool IsIndirectFarCall = IsFarCall && !IsDirectFarCall;
  const bool NeedsFarCallMemory = IsIndirectFarCall;

  MachineFunction &MF = DAG.getMachineFunction();
  bool Is64Bit        = Subtarget.is64Bit();
  bool IsWin64 = Subtarget.isCallingConvWin64(CallConv);
  bool ShouldGuaranteeTCO = shouldGuaranteeTCO(
      CallConv, MF.getTarget().Options.GuaranteedTailCallOpt);
  X86MachineFunctionInfo *X86Info = MF.getInfo<X86MachineFunctionInfo>();
  bool HasNCSR = (CB && isa<CallInst>(CB) &&
                  CB->hasFnAttr("no_caller_saved_registers"));
  bool IsIndirectCall = (CB && isa<CallInst>(CB) && CB->isIndirectCall());
  bool IsCFICall = IsIndirectCall && CLI.CFIType;
  const Module *M = MF.getFunction().getParent();

  // If the indirect call target has the nocf_check attribute, the call needs
  // the NOTRACK prefix. For simplicity just disable tail calls as there are
  // so many variants.
  // FIXME: This will cause backend errors if the user forces the issue.
  bool IsNoTrackIndirectCall = IsIndirectCall && CB->doesNoCfCheck() &&
                               M->getModuleFlag("cf-protection-branch");
  if (IsNoTrackIndirectCall)
          MemOpChains2.push_back(CreateCopyOfByValArgument(
              ByValSrc, DstAddr, Chain, Flags, DAG, dl));
        }
      } else {
        // Store relative to framepointer.
        MemOpChains2.push_back(DAG.getStore(
            Chain, dl, Arg, FIN,
            MachinePointerInfo::getFixedStack(DAG.getMachineFunction(), FI)));
      }
    }

    if (!MemOpChains2.empty())
      Chain = DAG.getNode(ISD::TokenFactor, dl, MVT::Other, MemOpChains2);

    // Store the return address to the appropriate stack slot.
    Chain = EmitTailCallStoreRetAddr(DAG, MF, Chain, RetAddrFrIdx,
                                     getPointerTy(DAG.getDataLayout()),
                                     RegInfo->getSlotSize(), FPDiff, dl);
  }

  // Materialize an indirect m16:16 target before creating the glued
  // outgoing-register copies. This keeps the last CopyToReg adjacent to the
  // call while the call chain still depends on the full-width target store.
  if (NeedsFarCallMemory)
    Callee = materializeIA16FarCallTargetInMemory(Callee, Chain, DAG, dl);

  // Build a sequence of copy-to-reg nodes chained together with token chain
  // and glue operands which copy the outgoing args into registers.
  SDValue InGlue;
  for (const auto &[Reg, N] : RegsToPass) {
    Chain = DAG.getCopyToReg(Chain, dl, Reg, N, InGlue);
    InGlue = Chain.getValue(1);
  }

  bool IsImpCall = false;
  bool IsCFGuardCall = false;
  if (DAG.getTarget().getCodeModel() == CodeModel::Large) {
    assert(Is64Bit && "Large code model is only legal in 64-bit mode.");
    // In the 64-bit large code model, we have to make all calls
    // through a register, since the call instruction's 32-bit
    // pc-relative offset may not be large enough to hold the whole
    // address.
  } else if (IsDirectFarCall) {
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
  } else if (Subtarget.isTarget64BitILP32() &&
             Callee.getValueType() == MVT::i32) {
    // Zero-extend the 32-bit Callee address into a 64-bit according to x32 ABI
    Callee = DAG.getNode(ISD::ZERO_EXTEND, dl, MVT::i64, Callee);
  } else if (Is64Bit && CB && isCFGuardCall(CB)) {
    // We'll use a specific psuedo instruction for tail calls to control flow
    // guard functions to guarantee the instruction used for the call. To do
    // this we need to unwrap the load now and use the CFG Func GV as the
    // callee.
    IsCFGuardCall = true;
    auto *LoadNode = cast<LoadSDNode>(Callee);
    GlobalAddressSDNode *GA =
        cast<GlobalAddressSDNode>(unwrapAddress(LoadNode->getBasePtr()));
    Chain = DAG.getNode(X86ISD::IMP_CALL, dl, NodeTys, Ops);
  } else if (IsNoTrackIndirectCall) {
    Chain = DAG.getNode(X86ISD::NT_CALL, dl, NodeTys, Ops);
  } else if (IsCFGuardCall) {
    Chain = DAG.getNode(X86ISD::CALL_GLOBALADDR, dl, NodeTys, Ops);
  } else if (CLI.CB && objcarc::hasAttachedCallOpBundle(CLI.CB)) {
    // Calls with a "clang.arc.attachedcall" bundle are special. They should be
    // expanded to the call, directly followed by a special marker sequence and
    // a call to a ObjC library function. Use the CALL_RVMARKER to do that.
    assert(!isTailCall &&
           "tail calls cannot be marked with clang.arc.attachedcall");
    assert(Is64Bit && "clang.arc.attachedcall is only supported in 64bit mode");

    // Add a target global address for the retainRV/claimRV runtime function
    // just before the call target.
    Function *ARCFn = *objcarc::getAttachedARCFunction(CLI.CB);
    auto PtrVT = getPointerTy(DAG.getDataLayout());
    auto GA = DAG.getTargetGlobalAddress(ARCFn, dl, PtrVT);
    Ops.insert(Ops.begin() + 1, GA);
    Chain = DAG.getNode(X86ISD::CALL_RVMARKER, dl, NodeTys, Ops);
  } else if (NeedsFarCallMemory) {
    Chain = DAG.getNode(X86ISD::FARCALL_MEM, dl, NodeTys, Ops);
  } else if (IsFarCall) {
    Chain = DAG.getNode(X86ISD::FARCALL, dl, NodeTys, Ops);
  } else {
    Chain = DAG.getNode(X86ISD::CALL, dl, NodeTys, Ops);
  }

  if (IsCFICall)
    Chain.getNode()->setCFIType(CLI.CFIType->getZExtValue());

  InGlue = Chain.getValue(1);
  DAG.addNoMergeSiteInfo(Chain.getNode(), CLI.NoMerge);
  DAG.addCallSiteInfo(Chain.getNode(), std::move(CSInfo));

  // Save heapallocsite metadata.
  if (CLI.CB)
    if (MDNode *HeapAlloc = CLI.CB->getMetadata("heapallocsite"))
      DAG.addHeapAllocSite(Chain.getNode(), HeapAlloc);

  // Create the CALLSEQ_END node.
  unsigned NumBytesForCalleeToPop = 0; // Callee pops nothing.
  if (X86::isCalleePop(CallConv, Is64Bit, isVarArg,
