//===-- VAXISelLowering.cpp - VAX DAG Lowering Implementation ---------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// This file implements the VAXTargetLowering class.
//
//===----------------------------------------------------------------------===//

#include "VAXISelLowering.h"
#include "llvm/CodeGen/MachineInstrBuilder.h"
// VAX branch condition numbers (match VAXInstrInfo.td VAXBrCC immediates).
namespace VAXCC {
enum : uint8_t {
  CC_UGT = 2, CC_ULE = 3, CC_ULT = 4, CC_UGE = 5,
  CC_NE = 6, CC_EQ = 7, CC_GE = 12, CC_LT = 13, CC_GT = 14, CC_LE = 15,
};
} // namespace VAXCC
#include "VAXMachineFunctionInfo.h"
#include "VAXSubtarget.h"
#include "VAXTargetMachine.h"
#include "VAXTargetObjectFile.h"
#include "MCTargetDesc/VAXBaseInfo.h"
#include "llvm/ADT/APInt.h"
#include "llvm/ADT/ArrayRef.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/ADT/StringRef.h"
#include "llvm/ADT/StringSwitch.h"
#include "llvm/CodeGen/CallingConvLower.h"
#include "llvm/CodeGen/MachineFrameInfo.h"
#include "llvm/CodeGen/MachineFunction.h"
#include "llvm/CodeGen/MachineMemOperand.h"
#include "llvm/CodeGen/MachineRegisterInfo.h"
#include "llvm/CodeGen/SelectionDAG.h"
#include "llvm/CodeGen/SelectionDAGNodes.h"
#include "llvm/CodeGen/TargetCallingConv.h"
#include "llvm/CodeGen/ValueTypes.h"
#include "llvm/CodeGenTypes/MachineValueType.h"
#include "llvm/IR/CallingConv.h"
#include "llvm/IR/DerivedTypes.h"
#include "llvm/IR/Function.h"
#include "llvm/IR/GlobalValue.h"
#include "llvm/IR/IntrinsicsVAX.h"
#include "llvm/IR/LLVMContext.h"
#include "llvm/IR/Module.h"
#include "llvm/Support/Casting.h"
#include "llvm/Support/CodeGen.h"
#include "llvm/Support/CommandLine.h"
#include "llvm/Support/Debug.h"
#include "llvm/Support/ErrorHandling.h"
#include "llvm/Support/KnownBits.h"
#include "llvm/Support/MathExtras.h"
#include "llvm/Support/raw_ostream.h"
#include "llvm/Target/TargetMachine.h"
#include <cassert>
#include <cmath>
#include <cstdint>
#include <cstdlib>
#include <utility>

#define DEBUG_TYPE "vax-lower"

using namespace llvm;

// Limit on number of instructions the lowered multiplication may have before a
// call to the library function should be generated instead. The threshold is
// currently set to 14 as this was the smallest threshold that resulted in all
// constant multiplications being lowered. A threshold of 5 covered all cases
// except for one multiplication which required 14. mulsi3 requires 16
// instructions (including the prologue and epilogue but excluding instructions
// at call site). Until we can inline mulsi3, generating at most 14 instructions
// will be faster than invoking mulsi3.
static bool isVAXNativeAtomicSize(Type *Ty, const DataLayout &DL,
                                  Align Alignment) {
  TypeSize StoreSize = DL.getTypeStoreSize(Ty);
  if (StoreSize.isScalable())
    return false;

  uint64_t Size = StoreSize.getFixedValue();
  return (Size == 1 || Size == 2 || Size == 4) &&
         Alignment.value() >= Size;
}

static bool isVAXAtomicSyncScope(SyncScope::ID Scope) {
  return Scope == SyncScope::System || Scope == SyncScope::SingleThread;
}

TargetLoweringBase::AtomicExpansionKind
VAXTargetLowering::shouldExpandAtomicLoadInIR(const LoadInst *LI) const {
  if (!isVAXNativeAtomicSize(LI->getType(), LI->getModule()->getDataLayout(),
                             LI->getAlign()) ||
      !isVAXAtomicSyncScope(LI->getSyncScopeID()))
    return AtomicExpansionKind::None;

  switch (LI->getOrdering()) {
  case AtomicOrdering::Unordered:
  case AtomicOrdering::Monotonic:
  case AtomicOrdering::Acquire:
  case AtomicOrdering::SequentiallyConsistent:
    return AtomicExpansionKind::Native;
  default:
    return AtomicExpansionKind::None;
  }
}

VAXTargetLowering::VAXTargetLowering(const TargetMachine &TM,
                                         const VAXSubtarget &STI)
    : TargetLowering(TM, STI) {
  // Set up the register classes: VAX is a 32-bit integer machine.
  addRegisterClass(MVT::i32, &VAX::GPRRegClass);
  for (MVT VT : {MVT::i8, MVT::i16})
    setOperationAction(ISD::SIGN_EXTEND_INREG, VT, Expand);
  // i8/i16 arithmetic promotes to i32; i64 uses libcalls + ADWC/ASHL parts.
  for (auto OP : {ISD::ADD, ISD::SUB, ISD::AND, ISD::OR, ISD::XOR,
                  ISD::SHL, ISD::SRL, ISD::SRA, ISD::MUL}) {
    setOperationAction(OP, MVT::i8, Promote);
    setOperationAction(OP, MVT::i16, Promote);
  }
  for (auto OP : {ISD::SDIV, ISD::UDIV, ISD::SREM, ISD::UREM, ISD::SDIVREM,
                  ISD::UDIVREM}) {
    setOperationAction(OP, MVT::i8, Promote);
    setOperationAction(OP, MVT::i16, Promote);
  }
  setOperationAction(ISD::MUL, MVT::i64, LibCall);
  // i64 add/sub legalize via ADDC/SUBB parts + libcalls for mul/div.
  for (auto OP : {ISD::ADD, ISD::SUB}) {
    setOperationAction(OP, MVT::i64, Expand);
  }
  // LLVM VAX uses software IEEE binary32 and binary64. Type legalization
  // softens them to integer values and uses the VAX compiler-rt entry points.
  setOperationAction(ISD::FADD, MVT::f32, LibCall);
  setOperationAction(ISD::FADD, MVT::f64, LibCall);
  setOperationAction(ISD::FSUB, MVT::f32, LibCall);
  setOperationAction(ISD::FSUB, MVT::f64, LibCall);
  setOperationAction(ISD::FMUL, MVT::f32, LibCall);
  setOperationAction(ISD::FMUL, MVT::f64, LibCall);
  setOperationAction(ISD::FDIV, MVT::f32, LibCall);
  setOperationAction(ISD::FDIV, MVT::f64, LibCall);

  // Compute derived properties from the register classes
  TRI = STI.getRegisterInfo();
  computeRegisterProperties(TRI);

  setStackPointerRegisterToSaveRestore(VAX::SP);

  setOperationAction(ISD::BR_CC, MVT::i32, Custom);
  setOperationAction(ISD::BR_JT, MVT::Other, Expand);
  setOperationAction(ISD::BRCOND, MVT::Other, Expand);
  // VAX selects lower to a compare and a control-flow diamond.
  setOperationAction(ISD::SETCC, MVT::i32, Expand);
  setOperationAction(ISD::SELECT, MVT::i32, Expand);
  setOperationAction(ISD::SELECT_CC, MVT::i32, Custom);

  setOperationAction(ISD::GlobalAddress, MVT::i32, Custom);
  setOperationAction(ISD::GlobalTLSAddress, MVT::i32, Custom);
  setOperationAction(ISD::INTRINSIC_W_CHAIN, MVT::Other, Custom);
  setOperationAction(ISD::BlockAddress, MVT::i32, Custom);
  setOperationAction(ISD::JumpTable, MVT::i32, Custom);
  setOperationAction(ISD::ConstantPool, MVT::i32, Custom);

  setOperationAction(ISD::DYNAMIC_STACKALLOC, MVT::i32, Custom);
  setOperationAction(ISD::STACKSAVE, MVT::Other, Expand);
  setOperationAction(ISD::STACKRESTORE, MVT::Other, Expand);

  setOperationAction(ISD::VASTART, MVT::Other, Custom);
  setOperationAction(ISD::VAARG, MVT::Other, Expand);
  setOperationAction(ISD::VACOPY, MVT::Other, Expand);
  setOperationAction(ISD::VAEND, MVT::Other, Expand);

  setOperationAction(ISD::SDIV, MVT::i32, Legal);
  setOperationAction(ISD::UDIV, MVT::i32, Custom);
  setOperationAction(ISD::SREM, MVT::i32, Custom);
  setOperationAction(ISD::UREM, MVT::i32, Custom);
  setOperationAction(ISD::SDIVREM, MVT::i32, Expand);
  setOperationAction(ISD::UDIVREM, MVT::i32, Expand);

  // MULL3 directly implements the low 32 bits of signed or unsigned multiply.
  // Returning no value from custom lowering instead requests a libcall.
  setOperationAction(ISD::MUL, MVT::i32, Legal);
  setOperationAction(ISD::MULHU, MVT::i32, Expand);
  setOperationAction(ISD::MULHS, MVT::i32, Expand);
  setOperationAction(ISD::UMUL_LOHI, MVT::i32, Expand);
  setOperationAction(ISD::SMUL_LOHI, MVT::i32, Expand);

  setOperationAction(ISD::ROTR, MVT::i32, Expand);
  setOperationAction(ISD::ROTL, MVT::i32, Expand);
  setOperationAction(ISD::SHL_PARTS, MVT::i32, Custom);
  setOperationAction(ISD::SRL_PARTS, MVT::i32, Custom);
  setOperationAction(ISD::SRA_PARTS, MVT::i32, Custom);

  setOperationAction(ISD::BSWAP, MVT::i32, Expand);
  // No bit-count hardware on VAX integer subset: expand.
  setOperationAction(ISD::CTPOP, MVT::i32, Expand);
  setOperationAction(ISD::CTLZ, MVT::i32, Expand);
  setOperationAction(ISD::CTTZ, MVT::i32, Expand);

  setOperationAction(ISD::SIGN_EXTEND_INREG, MVT::i1, Expand);
  setOperationAction(ISD::SIGN_EXTEND_INREG, MVT::i8, Expand);
  setOperationAction(ISD::SIGN_EXTEND_INREG, MVT::i16, Expand);

  // Extended load operations for i1 types must be promoted
  for (MVT VT : MVT::integer_valuetypes()) {
    setLoadExtAction(ISD::EXTLOAD, VT, MVT::i1, Promote);
    setLoadExtAction(ISD::ZEXTLOAD, VT, MVT::i1, Promote);
    setLoadExtAction(ISD::SEXTLOAD, VT, MVT::i1, Promote);
  }

  setTargetDAGCombine({ISD::ADD, ISD::SUB, ISD::AND, ISD::OR, ISD::XOR});

  // Function alignments
  setMinFunctionAlignment(Align(4));
  setPrefFunctionAlignment(Align(4));

  setJumpIsExpensive(true);

  // TODO: Setting the minimum jump table entries needed before a
  // switch is transformed to a jump table to 100 to avoid creating jump tables
  // as this was causing bad performance compared to a large group of if
  // statements. Re-evaluate this on new benchmarks.
  setMinimumJumpTableEntries(100);

  MaxStoresPerMemset = 16; // For @llvm.memset -> sequence of stores
  MaxStoresPerMemsetOptSize = 8;
  MaxStoresPerMemcpy = 16; // For @llvm.memcpy -> sequence of stores
  MaxStoresPerMemcpyOptSize = 8;
  MaxStoresPerMemmove = 16; // For @llvm.memmove -> sequence of stores
  MaxStoresPerMemmoveOptSize = 8;

  // Booleans always contain 0 or 1.
  setBooleanContents(ZeroOrOneBooleanContent);
  setBooleanVectorContents(ZeroOrOneBooleanContent);

  // The maximum width remains zero because the target runtime, rather than
  // native instructions, implements stores, RMW, and compare-exchange. Loads
  // are enabled separately only for the widths with a native aligned access.
  setMaxAtomicSizeInBitsSupported(0);
  for (MVT VT : {MVT::i8, MVT::i16, MVT::i32})
    setOperationAction(ISD::ATOMIC_LOAD, VT, Legal);
  // i8 and i16 atomic loads are promoted to i32 during SelectionDAG
  // legalization. Keep the extension-form atomics legal so the native byte
  // and word load patterns below can select them instead of falling back to
  // an unsupported atomic compare-and-swap.
  setAtomicLoadExtAction({ISD::EXTLOAD, ISD::SEXTLOAD, ISD::ZEXTLOAD},
                         MVT::i32, {MVT::i8, MVT::i16}, Legal);
  setOperationAction(ISD::ATOMIC_FENCE, MVT::Other, Custom);
}

EVT VAXTargetLowering::getSetCCResultType(const DataLayout &DL,
                                           LLVMContext &Context, EVT VT) const {
  if (VT.isVector())
    return EVT::getVectorVT(Context, MVT::i1, VT.getVectorElementCount());
  return getPointerTy(DL);
}

SDValue VAXTargetLowering::LowerOperation(SDValue Op, SelectionDAG &DAG) const {
  switch (Op.getOpcode()) {
  case ISD::ATOMIC_FENCE:
    if (Op.getConstantOperandVal(2) == SyncScope::SingleThread)
      return DAG.getNode(ISD::MEMBARRIER, SDLoc(Op), MVT::Other,
                         Op.getOperand(0));
    // Use SelectionDAG's full __sync_synchronize runtime fallback.
    return SDValue();
  case ISD::SELECT_CC:
    return DAG.getNode(
        VAXISD::SELECT_CC, SDLoc(Op), MVT::i32, Op.getOperand(0),
        Op.getOperand(1), Op.getOperand(2), Op.getOperand(3),
        DAG.getTargetConstant(cast<CondCodeSDNode>(Op.getOperand(4))->get(),
                              SDLoc(Op), MVT::i32));
  case ISD::MUL:
    return LowerMUL(Op, DAG);
  case ISD::SREM:
    return LowerSREM(Op, DAG);
  case ISD::UDIV:
    return LowerUDIV(Op, DAG);
  case ISD::UREM:
    return LowerUREM(Op, DAG);
  case ISD::BR_CC:
    return LowerBR_CC(Op, DAG);
  case ISD::ConstantPool:
    return LowerConstantPool(Op, DAG);
  case ISD::GlobalAddress:
    return LowerGlobalAddress(Op, DAG);
  case ISD::GlobalTLSAddress:
    return LowerGlobalTLSAddress(Op, DAG);
  case ISD::INTRINSIC_W_CHAIN:
    if (Op.getConstantOperandVal(1) == Intrinsic::vax_threadlocal_address)
      return LowerGlobalTLSAddress(Op.getOperand(2), DAG, Op.getOperand(0));
    return SDValue();
  case ISD::BlockAddress:
    return LowerBlockAddress(Op, DAG);
  case ISD::JumpTable:
    return LowerJumpTable(Op, DAG);
  case ISD::SHL_PARTS:
    return LowerSHL_PARTS(Op, DAG);
  case ISD::SRL_PARTS:
  case ISD::SRA_PARTS:
    return LowerSRL_PARTS(Op, DAG);
  case ISD::VASTART:
    return LowerVASTART(Op, DAG);
  case ISD::DYNAMIC_STACKALLOC:
    return LowerDYNAMIC_STACKALLOC(Op, DAG);
  case ISD::RETURNADDR:
    return LowerRETURNADDR(Op, DAG);
  case ISD::FRAMEADDR:
    return LowerFRAMEADDR(Op, DAG);
  default:
    llvm_unreachable("unimplemented operand");
  }
}

// VAX DIVL3 is signed and accepts only longword operands.  For an unsigned
// divisor below 2^31, divide floor(dividend / 2) by the divisor; this keeps
// both DIVL3 operands nonnegative and its quotient in range. Doubling that
// quotient and comparing the residual unsigned value corrects the low bit.
// If the divisor has its high bit set, the unsigned quotient can only be 0 or
// 1, so handle that case with an unsigned compare.  Use divisor 1 for the
// speculative DIVL3 in this case; zero remains zero and LLVM division by zero
// is undefined.
static SDValue LowerUnsignedDIV32(SDValue Dividend, SDValue Divisor,
                                 const SDLoc &DL, SelectionDAG &DAG) {
  SDValue Zero = DAG.getConstant(0, DL, MVT::i32);
  SDValue One = DAG.getConstant(1, DL, MVT::i32);
  auto SelectCC = [&](SDValue LHS, SDValue RHS, SDValue TrueValue,
                      SDValue FalseValue, ISD::CondCode CC) {
    return DAG.getNode(ISD::SELECT_CC, DL, MVT::i32, LHS, RHS, TrueValue,
                       FalseValue, DAG.getCondCode(CC));
  };

  SDValue SafeDivisor =
      SelectCC(Divisor, Zero, One, Divisor, ISD::SETLT);
  SDValue HalfDividend =
      DAG.getNode(ISD::SRL, DL, MVT::i32, Dividend, One);
  SDValue HalfQuotient =
      DAG.getNode(ISD::SDIV, DL, MVT::i32, HalfDividend, SafeDivisor);
  SDValue EvenQuotient =
      DAG.getNode(ISD::SHL, DL, MVT::i32, HalfQuotient, One);
  SDValue Consumed =
      DAG.getNode(ISD::MUL, DL, MVT::i32, EvenQuotient, SafeDivisor);
  SDValue Residual =
      DAG.getNode(ISD::SUB, DL, MVT::i32, Dividend, Consumed);
  SDValue Corrected = SelectCC(Residual, Divisor, One, Zero, ISD::SETUGE);
  SDValue SmallDivisorQuotient =
      DAG.getNode(ISD::ADD, DL, MVT::i32, EvenQuotient, Corrected);

  SDValue LargeDivisorQuotient =
      SelectCC(Dividend, Divisor, One, Zero, ISD::SETUGE);
  return SelectCC(Divisor, Zero, LargeDivisorQuotient,
                  SmallDivisorQuotient, ISD::SETLT);
}

SDValue VAXTargetLowering::LowerSREM(SDValue Op, SelectionDAG &DAG) const {
  SDLoc DL(Op);
  SDValue Dividend = Op.getOperand(0);
  SDValue Divisor = Op.getOperand(1);
  SDValue Quotient =
      DAG.getNode(ISD::SDIV, DL, MVT::i32, Dividend, Divisor);
  SDValue Product = DAG.getNode(ISD::MUL, DL, MVT::i32, Quotient, Divisor);
  return DAG.getNode(ISD::SUB, DL, MVT::i32, Dividend, Product);
}

SDValue VAXTargetLowering::LowerUDIV(SDValue Op, SelectionDAG &DAG) const {
  return LowerUnsignedDIV32(Op.getOperand(0), Op.getOperand(1), SDLoc(Op), DAG);
}

SDValue VAXTargetLowering::LowerUREM(SDValue Op, SelectionDAG &DAG) const {
  SDValue Dividend = Op.getOperand(0);
  SDValue Divisor = Op.getOperand(1);
  SDValue Quotient = LowerUnsignedDIV32(Dividend, Divisor, SDLoc(Op), DAG);
  SDValue Product = DAG.getNode(ISD::MUL, SDLoc(Op), MVT::i32, Quotient, Divisor);
  return DAG.getNode(ISD::SUB, SDLoc(Op), MVT::i32, Dividend, Product);
}

//===----------------------------------------------------------------------===//
//                       VAX Inline Assembly Support
//===----------------------------------------------------------------------===//

Register VAXTargetLowering::getRegisterByName(
  const char *RegName, LLT /*VT*/,
  const MachineFunction & /*MF*/) const {
  // Only special (unallocatable) registers are matched by name.
  Register Reg = StringSwitch<Register>(RegName)
                     .Case("ap", VAX::AP)
                     .Case("fp", VAX::FP)
                     .Case("sp", VAX::SP)
                     .Case("pc", VAX::PC)
                     .Default(Register());
  return Reg;
}

std::pair<unsigned, const TargetRegisterClass *>
VAXTargetLowering::getRegForInlineAsmConstraint(const TargetRegisterInfo *TRI,
                                                  StringRef Constraint,
                                                  MVT VT) const {
  if (Constraint.size() == 1)
    // GCC Constraint Letters
    switch (Constraint[0]) {
    case 'r': // GENERAL_REGS
      return std::make_pair(0U, &VAX::GPRRegClass);
    default:
      break;
    }

  return TargetLowering::getRegForInlineAsmConstraint(TRI, Constraint, VT);
}

// Examine constraint type and operand type and determine a weight value.
// This object must already have been set up with the operand type
// and the current alternative constraint selected.
TargetLowering::ConstraintWeight
VAXTargetLowering::getSingleConstraintMatchWeight(
    AsmOperandInfo &Info, const char *Constraint) const {
  ConstraintWeight Weight = CW_Invalid;
  Value *CallOperandVal = Info.CallOperandVal;
  // If we don't have a value, we can't do a match,
  // but allow it at the lowest weight.
  if (CallOperandVal == nullptr)
    return CW_Default;
  // Look at the constraint type.
  switch (*Constraint) {
  case 'I': // signed 16 bit immediate
  case 'J': // integer zero
  case 'K': // unsigned 16 bit immediate
  case 'L': // immediate in the range 0 to 31
  case 'M': // signed 32 bit immediate where lower 16 bits are 0
  case 'N': // signed 26 bit immediate
  case 'O': // integer zero
    if (isa<ConstantInt>(CallOperandVal))
      Weight = CW_Constant;
    break;
  default:
    Weight = TargetLowering::getSingleConstraintMatchWeight(Info, Constraint);
    break;
  }
  return Weight;
}

// LowerAsmOperandForConstraint - Lower the specified operand into the Ops
// vector.  If it is invalid, don't add anything to Ops.
void VAXTargetLowering::LowerAsmOperandForConstraint(
    SDValue Op, StringRef Constraint, std::vector<SDValue> &Ops,
    SelectionDAG &DAG) const {
  SDValue Result;

  // Only support length 1 constraints for now.
  if (Constraint.size() > 1)
    return;

  char ConstraintLetter = Constraint[0];
  switch (ConstraintLetter) {
  case 'I': // Signed 16 bit constant
    // If this fails, the parent routine will give an error
    if (ConstantSDNode *C = dyn_cast<ConstantSDNode>(Op)) {
      if (isInt<16>(C->getSExtValue())) {
        Result = DAG.getTargetConstant(C->getSExtValue(), SDLoc(C),
                                       Op.getValueType());
        break;
      }
    }
    return;
  case 'J': // integer zero
  case 'O':
    if (ConstantSDNode *C = dyn_cast<ConstantSDNode>(Op)) {
      if (C->getZExtValue() == 0) {
        Result = DAG.getTargetConstant(0, SDLoc(C), Op.getValueType());
        break;
      }
    }
    return;
  case 'K': // unsigned 16 bit immediate
    if (ConstantSDNode *C = dyn_cast<ConstantSDNode>(Op)) {
      if (isUInt<16>(C->getZExtValue())) {
        Result = DAG.getTargetConstant(C->getSExtValue(), SDLoc(C),
                                       Op.getValueType());
        break;
      }
    }
    return;
  case 'L': // immediate in the range 0 to 31
    if (ConstantSDNode *C = dyn_cast<ConstantSDNode>(Op)) {
      if (C->getZExtValue() <= 31) {
        Result = DAG.getTargetConstant(C->getZExtValue(), SDLoc(C),
                                       Op.getValueType());
        break;
      }
    }
    return;
  case 'M': // signed 32 bit immediate where lower 16 bits are 0
    if (ConstantSDNode *C = dyn_cast<ConstantSDNode>(Op)) {
      int64_t Val = C->getSExtValue();
      if ((isInt<32>(Val)) && ((Val & 0xffff) == 0)) {
        Result = DAG.getTargetConstant(Val, SDLoc(C), Op.getValueType());
        break;
      }
    }
    return;
  case 'N': // signed 26 bit immediate
    if (ConstantSDNode *C = dyn_cast<ConstantSDNode>(Op)) {
      int64_t Val = C->getSExtValue();
      if ((Val >= -33554432) && (Val <= 33554431)) {
        Result = DAG.getTargetConstant(Val, SDLoc(C), Op.getValueType());
        break;
      }
    }
    return;
  default:
    break; // This will fall through to the generic implementation
  }

  if (Result.getNode()) {
    Ops.push_back(Result);
    return;
  }

  TargetLowering::LowerAsmOperandForConstraint(Op, Constraint, Ops, DAG);
}

//===----------------------------------------------------------------------===//
//                      Calling Convention Implementation
//===----------------------------------------------------------------------===//

#define GET_CALLING_CONV_IMPL
#include "VAXGenCallingConv.inc"

// TableGen already emits CC_VAX32_VarArg; keep a distinct helper for the
// fixed-args fast path that forwards to the default stack convention.
static bool CC_VAX32_Fast(unsigned ValNo, MVT ValVT, MVT LocVT,
                           CCValAssign::LocInfo LocInfo,
                           ISD::ArgFlagsTy ArgFlags, Type *OrigTy,
                           CCState &State) {
  return CC_VAX32(ValNo, ValVT, LocVT, LocInfo, ArgFlags, OrigTy, State);
}

SDValue VAXTargetLowering::LowerFormalArguments(
    SDValue Chain, CallingConv::ID CallConv, bool IsVarArg,
    const SmallVectorImpl<ISD::InputArg> &Ins, const SDLoc &DL,
    SelectionDAG &DAG, SmallVectorImpl<SDValue> &InVals) const {
  switch (CallConv) {
  case CallingConv::C:
  case CallingConv::Fast:
    return LowerCCCArguments(Chain, CallConv, IsVarArg, Ins, DL, DAG, InVals);
  default:
    report_fatal_error("Unsupported calling convention");
  }
}

SDValue VAXTargetLowering::LowerCall(TargetLowering::CallLoweringInfo &CLI,
                                       SmallVectorImpl<SDValue> &InVals) const {
  SelectionDAG &DAG = CLI.DAG;
  SDLoc &DL = CLI.DL;
  SmallVectorImpl<ISD::OutputArg> &Outs = CLI.Outs;
  SmallVectorImpl<SDValue> &OutVals = CLI.OutVals;
  SmallVectorImpl<ISD::InputArg> &Ins = CLI.Ins;
  SDValue Chain = CLI.Chain;
  SDValue Callee = CLI.Callee;
  bool &IsTailCall = CLI.IsTailCall;
  CallingConv::ID CallConv = CLI.CallConv;
  bool IsVarArg = CLI.IsVarArg;

  // VAX target does not yet support tail call optimization.
  IsTailCall = false;

  switch (CallConv) {
  case CallingConv::Fast:
  case CallingConv::C:
    return LowerCCCCallTo(Chain, Callee, CallConv, IsVarArg, IsTailCall, Outs,
                          OutVals, Ins, DL, DAG, InVals);
  default:
    report_fatal_error("Unsupported calling convention");
  }
}

// LowerCCCArguments - transform physical registers into virtual registers and
// generate load operations for arguments places on the stack.
SDValue VAXTargetLowering::LowerCCCArguments(
    SDValue Chain, CallingConv::ID CallConv, bool IsVarArg,
    const SmallVectorImpl<ISD::InputArg> &Ins, const SDLoc &DL,
    SelectionDAG &DAG, SmallVectorImpl<SDValue> &InVals) const {
  MachineFunction &MF = DAG.getMachineFunction();
  MachineFrameInfo &MFI = MF.getFrameInfo();
  MachineRegisterInfo &RegInfo = MF.getRegInfo();
  VAXMachineFunctionInfo *VAXMFI = MF.getInfo<VAXMachineFunctionInfo>();

  // Assign locations to all of the incoming arguments.
  SmallVector<CCValAssign, 16> ArgLocs;
  CCState CCInfo(CallConv, IsVarArg, DAG.getMachineFunction(), ArgLocs,
                 *DAG.getContext());
  if (CallConv == CallingConv::Fast) {
    CCInfo.AnalyzeFormalArguments(Ins, CC_VAX32_Fast);
  } else {
    CCInfo.AnalyzeFormalArguments(Ins, CC_VAX32);
  }

  for (const CCValAssign &VA : ArgLocs) {
    if (VA.isRegLoc()) {
      // Arguments passed in registers
      EVT RegVT = VA.getLocVT();
      switch (RegVT.getSimpleVT().SimpleTy) {
      case MVT::i32: {
        Register VReg = RegInfo.createVirtualRegister(&VAX::GPRRegClass);
        RegInfo.addLiveIn(VA.getLocReg(), VReg);
        SDValue ArgValue = DAG.getCopyFromReg(Chain, DL, VReg, RegVT);

        // If this is an 8/16-bit value, it is really passed promoted to 32
        // bits. Insert an assert[sz]ext to capture this, then truncate to the
        // right size.
        if (VA.getLocInfo() == CCValAssign::SExt)
          ArgValue = DAG.getNode(ISD::AssertSext, DL, RegVT, ArgValue,
                                 DAG.getValueType(VA.getValVT()));
        else if (VA.getLocInfo() == CCValAssign::ZExt)
          ArgValue = DAG.getNode(ISD::AssertZext, DL, RegVT, ArgValue,
                                 DAG.getValueType(VA.getValVT()));

        if (VA.getLocInfo() != CCValAssign::Full)
          ArgValue = DAG.getNode(ISD::TRUNCATE, DL, VA.getValVT(), ArgValue);

        InVals.push_back(ArgValue);
        break;
      }
      default:
        LLVM_DEBUG(dbgs() << "LowerFormalArguments Unhandled argument type: "
                          << RegVT << "\n");
        llvm_unreachable("unhandled argument type");
      }
    } else {
      // Only arguments passed on the stack should make it here.
      assert(VA.isMemLoc());
      // Load the argument to a virtual register
      unsigned ObjSize = VA.getLocVT().getSizeInBits() / 8;
      // Check that the argument fits in stack slot
      if (ObjSize > 4) {
        errs() << "LowerFormalArguments Unhandled argument type: "
               << VA.getLocVT() << "\n";
      }
      // Create the frame index object for this incoming parameter...
      int FI = MFI.CreateFixedObject(ObjSize, VA.getLocMemOffset(), true);

      // Create the SelectionDAG nodes corresponding to a load
      // from this parameter
      SDValue FIN = DAG.getFrameIndex(FI, MVT::i32);
      InVals.push_back(DAG.getLoad(
          VA.getLocVT(), DL, Chain, FIN,
          MachinePointerInfo::getFixedStack(DAG.getMachineFunction(), FI)));
    }
  }

  // The VAX ABI for returning structs by value requires that we copy
  // the sret argument into rv for the return. Save the argument into
  // a virtual register so that we can access it from the return points.
  if (MF.getFunction().hasStructRetAttr()) {
    Register Reg = VAXMFI->getSRetReturnReg();
    if (!Reg) {
      Reg = MF.getRegInfo().createVirtualRegister(getRegClassFor(MVT::i32));
      VAXMFI->setSRetReturnReg(Reg);
    }
    SDValue Copy = DAG.getCopyToReg(DAG.getEntryNode(), DL, Reg, InVals[0]);
    Chain = DAG.getNode(ISD::TokenFactor, DL, MVT::Other, Copy, Chain);
  }

  if (IsVarArg) {
    // Record the frame index of the first variable argument
    // which is a value necessary to VASTART.
    int FI = MFI.CreateFixedObject(4, CCInfo.getStackSize(), true);
    VAXMFI->setVarArgsFrameIndex(FI);
  }

  return Chain;
}

bool VAXTargetLowering::CanLowerReturn(
    CallingConv::ID CallConv, MachineFunction &MF, bool IsVarArg,
    const SmallVectorImpl<ISD::OutputArg> &Outs, LLVMContext &Context,
    const Type *RetTy) const {
  SmallVector<CCValAssign, 16> RVLocs;
  CCState CCInfo(CallConv, IsVarArg, MF, RVLocs, Context);

  return CCInfo.CheckReturn(Outs, RetCC_VAX32);
}

SDValue
VAXTargetLowering::LowerReturn(SDValue Chain, CallingConv::ID CallConv,
                                 bool IsVarArg,
                                 const SmallVectorImpl<ISD::OutputArg> &Outs,
                                 const SmallVectorImpl<SDValue> &OutVals,
                                 const SDLoc &DL, SelectionDAG &DAG) const {
  // CCValAssign - represent the assignment of the return value to a location
  SmallVector<CCValAssign, 16> RVLocs;

  // CCState - Info about the registers and stack slot.
  CCState CCInfo(CallConv, IsVarArg, DAG.getMachineFunction(), RVLocs,
                 *DAG.getContext());

  // Analize return values.
  CCInfo.AnalyzeReturn(Outs, RetCC_VAX32);

  SDValue Glue;
  SmallVector<SDValue, 4> RetOps(1, Chain);

  // Copy the result values into the output registers.
  for (unsigned i = 0; i != RVLocs.size(); ++i) {
    CCValAssign &VA = RVLocs[i];
    assert(VA.isRegLoc() && "Can only return in registers!");

    Chain = DAG.getCopyToReg(Chain, DL, VA.getLocReg(), OutVals[i], Glue);

    // Guarantee that all emitted copies are stuck together with flags.
    Glue = Chain.getValue(1);
    RetOps.push_back(DAG.getRegister(VA.getLocReg(), VA.getLocVT()));
  }

  // The VAX ABI for returning structs by value requires that we copy
  // the sret argument into rv for the return. We saved the argument into
  // a virtual register in the entry block, so now we copy the value out
  // and into rv.
  if (DAG.getMachineFunction().getFunction().hasStructRetAttr()) {
    MachineFunction &MF = DAG.getMachineFunction();
    VAXMachineFunctionInfo *VAXMFI = MF.getInfo<VAXMachineFunctionInfo>();
    Register Reg = VAXMFI->getSRetReturnReg();
    assert(Reg &&
           "SRetReturnReg should have been set in LowerFormalArguments().");
    SDValue Val =
        DAG.getCopyFromReg(Chain, DL, Reg, getPointerTy(DAG.getDataLayout()));

    Chain = DAG.getCopyToReg(Chain, DL, VAX::R0, Val, Glue);
    Glue = Chain.getValue(1);
    RetOps.push_back(
        DAG.getRegister(VAX::R0, getPointerTy(DAG.getDataLayout())));
  }

  RetOps[0] = Chain; // Update chain

  unsigned Opc = VAXISD::RET_GLUE;
  if (Glue.getNode())
    RetOps.push_back(Glue);

  // Return Void
  return DAG.getNode(Opc, DL, MVT::Other,
                     ArrayRef<SDValue>(&RetOps[0], RetOps.size()));
}

// LowerCCCCallTo - functions arguments are copied from virtual regs to
// (physical regs)/(stack frame), CALLSEQ_START and CALLSEQ_END are emitted.
SDValue VAXTargetLowering::LowerCCCCallTo(
    SDValue Chain, SDValue Callee, CallingConv::ID CallConv, bool IsVarArg,
    bool /*IsTailCall*/, const SmallVectorImpl<ISD::OutputArg> &Outs,
    const SmallVectorImpl<SDValue> &OutVals,
    const SmallVectorImpl<ISD::InputArg> &Ins, const SDLoc &DL,
    SelectionDAG &DAG, SmallVectorImpl<SDValue> &InVals) const {
  // Analyze operands of the call, assigning locations to each operand.
  SmallVector<CCValAssign, 16> ArgLocs;
  CCState CCInfo(CallConv, IsVarArg, DAG.getMachineFunction(), ArgLocs,
                 *DAG.getContext());
  GlobalAddressSDNode *G = dyn_cast<GlobalAddressSDNode>(Callee);
  MachineFrameInfo &MFI = DAG.getMachineFunction().getFrameInfo();

  if (IsVarArg) {
    CCInfo.AnalyzeCallOperands(Outs, CC_VAX32_VarArg);
  } else {
    if (CallConv == CallingConv::Fast)
      CCInfo.AnalyzeCallOperands(Outs, CC_VAX32_Fast);
    else
      CCInfo.AnalyzeCallOperands(Outs, CC_VAX32);
  }

  // Get a count of how many bytes are to be pushed on the stack.
  unsigned NumBytes = CCInfo.getStackSize();
  if (NumBytes / 4 > 255)
    report_fatal_error("VAX CALLS supports at most 255 argument longwords");

  // Create local copies for byval args.
  SmallVector<SDValue, 8> ByValArgs;
  for (unsigned I = 0, E = Outs.size(); I != E; ++I) {
    ISD::ArgFlagsTy Flags = Outs[I].Flags;
    if (!Flags.isByVal())
      continue;

    SDValue Arg = OutVals[I];
    unsigned Size = Flags.getByValSize();
    Align Alignment = Flags.getNonZeroByValAlign();

    int FI = MFI.CreateStackObject(Size, Alignment, false);
    SDValue FIPtr = DAG.getFrameIndex(FI, getPointerTy(DAG.getDataLayout()));
    SDValue SizeNode = DAG.getConstant(Size, DL, MVT::i32);

    Chain = DAG.getMemcpy(Chain, DL, FIPtr, Arg, SizeNode, Alignment, Alignment,
                          /*IsVolatile=*/false,
                          /*AlwaysInline=*/false,
                          /*CI=*/nullptr, std::nullopt, MachinePointerInfo(),
                          MachinePointerInfo());
    ByValArgs.push_back(FIPtr);
  }

  Chain = DAG.getCALLSEQ_START(Chain, NumBytes, 0, DL);

  SmallVector<std::pair<unsigned, SDValue>, 4> RegsToPass;
  SmallVector<SDValue, 12> MemOpChains;
  SDValue StackPtr;

  // Walk the register/memloc assignments, inserting copies/loads.
  for (unsigned I = 0, J = 0, E = ArgLocs.size(); I != E; ++I) {
    CCValAssign &VA = ArgLocs[I];
    SDValue Arg = OutVals[I];
    ISD::ArgFlagsTy Flags = Outs[I].Flags;

    // Promote the value if needed.
    switch (VA.getLocInfo()) {
    case CCValAssign::Full:
      break;
    case CCValAssign::SExt:
      Arg = DAG.getNode(ISD::SIGN_EXTEND, DL, VA.getLocVT(), Arg);
      break;
    case CCValAssign::ZExt:
      Arg = DAG.getNode(ISD::ZERO_EXTEND, DL, VA.getLocVT(), Arg);
      break;
    case CCValAssign::AExt:
      Arg = DAG.getNode(ISD::ANY_EXTEND, DL, VA.getLocVT(), Arg);
      break;
    default:
      llvm_unreachable("Unknown loc info!");
    }

    // Use local copy if it is a byval arg.
    if (Flags.isByVal())
      Arg = ByValArgs[J++];

    // Arguments that can be passed on register must be kept at RegsToPass
    // vector
    if (VA.isRegLoc()) {
      RegsToPass.push_back(std::make_pair(VA.getLocReg(), Arg));
    } else {
      assert(VA.isMemLoc());

      if (StackPtr.getNode() == nullptr)
        StackPtr = DAG.getRegister(VAX::SP,
                                   getPointerTy(DAG.getDataLayout()));

      SDValue PtrOff =
          DAG.getNode(ISD::ADD, DL, getPointerTy(DAG.getDataLayout()), StackPtr,
                      DAG.getIntPtrConstant(VA.getLocMemOffset(), DL));

      MemOpChains.push_back(
          DAG.getStore(Chain, DL, Arg, PtrOff, MachinePointerInfo()));
    }
  }

  // Transform all store nodes into one single node because all store nodes are
  // independent of each other.
  if (!MemOpChains.empty())
    Chain = DAG.getNode(ISD::TokenFactor, DL, MVT::Other,
                        ArrayRef<SDValue>(&MemOpChains[0], MemOpChains.size()));

  SDValue InGlue;

  // Build a sequence of copy-to-reg nodes chained together with token chain and
  // flag operands which copy the outgoing args into registers.  The InGlue in
  // necessary since all emitted instructions must be stuck together.
  for (const auto &[Reg, N] : RegsToPass) {
    Chain = DAG.getCopyToReg(Chain, DL, Reg, N, InGlue);
    InGlue = Chain.getValue(1);
  }

  // If the callee is a GlobalAddress node (quite common, every direct call is)
  // turn it into a TargetGlobalAddress node so that legalize doesn't hack it.
  // Likewise ExternalSymbol -> TargetExternalSymbol.
  EVT PtrVT = getPointerTy(DAG.getDataLayout());
  if (G) {
    const GlobalValue *GV = G->getGlobal();
    if (G->getOffset()) {
      // The PLT entry is callable at its start. Form a computed address if
      // the IR requests an offset into the function.
      Callee = LowerGlobalAddress(Callee, DAG);
    } else {
      bool UsePLT = isPositionIndependent() &&
                    !getTargetMachine().shouldAssumeDSOLocal(GV);
      unsigned Flags = UsePLT ? VAXII::MO_PLT32 : VAXII::MO_NO_FLAG;
      Callee = DAG.getTargetGlobalAddress(GV, DL, PtrVT, 0, Flags);
    }
  } else if (ExternalSymbolSDNode *E = dyn_cast<ExternalSymbolSDNode>(Callee)) {
    unsigned Flags =
        isPositionIndependent() ? VAXII::MO_PLT32 : VAXII::MO_NO_FLAG;
    Callee = DAG.getTargetExternalSymbol(E->getSymbol(), PtrVT, Flags);
  }

  // Returns a chain & a flag for retval copy to use.
  SDVTList NodeTys = DAG.getVTList(MVT::Other, MVT::Glue);
  SmallVector<SDValue, 8> Ops;
  Ops.push_back(Chain);
  Ops.push_back(Callee);
  Ops.push_back(DAG.getTargetConstant(NumBytes / 4, DL, MVT::i32));

  // Add a register mask operand representing the call-preserved registers.
  // TODO: Should return-twice functions be handled?
  const uint32_t *Mask =
      TRI->getCallPreservedMask(DAG.getMachineFunction(), CallConv);
  assert(Mask && "Missing call preserved mask for calling convention");
  Ops.push_back(DAG.getRegisterMask(Mask));

  // Add argument registers to the end of the list so that they are
  // known live into the call.
  for (const auto &[Reg, N] : RegsToPass)
    Ops.push_back(DAG.getRegister(Reg, N.getValueType()));

  if (InGlue.getNode())
    Ops.push_back(InGlue);

  Chain = DAG.getNode(VAXISD::CALL, DL, NodeTys,
                      ArrayRef<SDValue>(&Ops[0], Ops.size()));
  InGlue = Chain.getValue(1);

  // Create the CALLSEQ_END node.
  Chain = DAG.getCALLSEQ_END(Chain, NumBytes, NumBytes, InGlue, DL);
  InGlue = Chain.getValue(1);

  // Handle result values, copying them out of physregs into vregs that we
  // return.
  return LowerCallResult(Chain, InGlue, CallConv, IsVarArg, Ins, DL, DAG,
                         InVals);
}

// LowerCallResult - Lower the result values of a call into the
// appropriate copies out of appropriate physical registers.
SDValue VAXTargetLowering::LowerCallResult(
    SDValue Chain, SDValue InGlue, CallingConv::ID CallConv, bool IsVarArg,
    const SmallVectorImpl<ISD::InputArg> &Ins, const SDLoc &DL,
    SelectionDAG &DAG, SmallVectorImpl<SDValue> &InVals) const {
  // Assign locations to each value returned by this call.
  SmallVector<CCValAssign, 16> RVLocs;
  CCState CCInfo(CallConv, IsVarArg, DAG.getMachineFunction(), RVLocs,
                 *DAG.getContext());

  CCInfo.AnalyzeCallResult(Ins, RetCC_VAX32);

  // Copy all of the result registers out of their specified physreg.
  for (unsigned I = 0; I != RVLocs.size(); ++I) {
    Chain = DAG.getCopyFromReg(Chain, DL, RVLocs[I].getLocReg(),
                               RVLocs[I].getValVT(), InGlue)
                .getValue(1);
    InGlue = Chain.getValue(2);
    InVals.push_back(Chain.getValue(0));
  }

  return Chain;
}

//===----------------------------------------------------------------------===//
//                      Custom Lowerings
//===----------------------------------------------------------------------===//

SDValue VAXTargetLowering::LowerBR_CC(SDValue Op, SelectionDAG &DAG) const {
  SDValue Chain = Op.getOperand(0);
  SDValue Cond = Op.getOperand(1);
  SDValue LHS = Op.getOperand(2);
  SDValue RHS = Op.getOperand(3);
  SDValue Dest = Op.getOperand(4);
  SDLoc DL(Op);

  unsigned CC;
  switch (cast<CondCodeSDNode>(Cond)->get()) {
  case ISD::SETEQ:
    CC = VAX::BEQL;
    break;
  case ISD::SETNE:
    CC = VAX::BNEQ;
    break;
  case ISD::SETLT:
    CC = VAX::BLSS;
    break;
  case ISD::SETLE:
    CC = VAX::BLEQ;
    break;
  case ISD::SETGT:
    CC = VAX::BGTR;
    break;
  case ISD::SETGE:
    CC = VAX::BGEQ;
    break;
  case ISD::SETULT:
    CC = VAX::BLSSU;
    break;
  case ISD::SETUGE:
    CC = VAX::BGEQU;
    break;
  case ISD::SETUGT:
    CC = VAX::BLSSU;
    std::swap(LHS, RHS);
    break;
  case ISD::SETULE:
    CC = VAX::BGEQU;
    std::swap(LHS, RHS);
    break;
  default:
    llvm_unreachable("unsupported integer branch condition");
  }
  SDValue TargetCC = DAG.getTargetConstant(CC, DL, MVT::i32);
  SDValue Glue = DAG.getNode(VAXISD::SET_FLAG, DL, MVT::Glue, LHS, RHS);

  return DAG.getNode(VAXISD::BR_CC, DL, Op.getValueType(), Chain, Dest,
                     TargetCC, Glue);
}

SDValue VAXTargetLowering::LowerMUL(SDValue Op, SelectionDAG &DAG) const {
  EVT VT = Op->getValueType(0);
  if (VT != MVT::i32)
    return SDValue();

  ConstantSDNode *C = dyn_cast<ConstantSDNode>(Op->getOperand(1));
  if (!C)
    return SDValue();

  int64_t MulAmt = C->getSExtValue();
  int32_t HighestOne = -1;
  uint32_t NonzeroEntries = 0;
  int SignedDigit[32] = {0};

  // Convert to non-adjacent form (NAF) signed-digit representation.
  // NAF is a signed-digit form where no adjacent digits are non-zero. It is the
  // minimal Hamming weight representation of a number (on average 1/3 of the
  // digits will be non-zero vs 1/2 for regular binary representation). And as
  // the non-zero digits will be the only digits contributing to the instruction
  // count, this is desirable. The next loop converts it to NAF (following the
  // approach in 'Guide to Elliptic Curve Cryptography' [ISBN: 038795273X]) by
  // choosing the non-zero coefficients such that the resulting quotient is
  // divisible by 2 which will cause the next coefficient to be zero.
  int64_t E = std::abs(MulAmt);
  int S = (MulAmt < 0 ? -1 : 1);
  int I = 0;
  while (E > 0) {
    int ZI = 0;
    if (E % 2 == 1) {
      ZI = 2 - (E % 4);
      if (ZI != 0)
        ++NonzeroEntries;
    }
    SignedDigit[I] = S * ZI;
    if (SignedDigit[I] == 1)
      HighestOne = I;
    E = (E - ZI) / 2;
    ++I;
  }

  // Compute number of instructions required. Due to differences in lowering
  // between the different processors this count is not exact.
  // Start by assuming a shift and a add/sub for every non-zero entry (hence
  // every non-zero entry requires 1 shift and 1 add/sub except for the first
  // entry).
  int32_t InstrRequired = 2 * NonzeroEntries - 1;
  // Correct possible over-adding due to shift by 0 (which is not emitted).
  if (std::abs(MulAmt) % 2 == 1)
    --InstrRequired;
  // Return if the form generated would exceed the instruction threshold.
  if (InstrRequired > static_cast<const VAXTargetMachine &>(getTargetMachine())
                          .getCLOpts().constant_mul_threshold)
    return SDValue();

  SDValue Res;
  SDLoc DL(Op);
  SDValue V = Op->getOperand(0);

  // Initialize the running sum. Set the running sum to the maximal shifted
  // positive value (i.e., largest i such that zi == 1 and MulAmt has V<<i as a
  // term NAF).
  if (HighestOne == -1)
    Res = DAG.getConstant(0, DL, MVT::i32);
  else {
    Res = DAG.getNode(ISD::SHL, DL, VT, V,
                      DAG.getConstant(HighestOne, DL, MVT::i32));
    SignedDigit[HighestOne] = 0;
  }

  // Assemble multiplication from shift, add, sub using NAF form and running
  // sum.
  for (unsigned int I = 0; I < std::size(SignedDigit); ++I) {
    if (SignedDigit[I] == 0)
      continue;

    // Shifted multiplicand (v<<i).
    SDValue Op =
        DAG.getNode(ISD::SHL, DL, VT, V, DAG.getConstant(I, DL, MVT::i32));
    if (SignedDigit[I] == 1)
      Res = DAG.getNode(ISD::ADD, DL, VT, Res, Op);
    else if (SignedDigit[I] == -1)
      Res = DAG.getNode(ISD::SUB, DL, VT, Res, Op);
  }
  return Res;
}

SDValue VAXTargetLowering::LowerVASTART(SDValue Op, SelectionDAG &DAG) const {
  MachineFunction &MF = DAG.getMachineFunction();
  VAXMachineFunctionInfo *FuncInfo = MF.getInfo<VAXMachineFunctionInfo>();

  SDLoc DL(Op);
  SDValue FI = DAG.getFrameIndex(FuncInfo->getVarArgsFrameIndex(),
                                 getPointerTy(DAG.getDataLayout()));

  // vastart just stores the address of the VarArgsFrameIndex slot into the
  // memory location argument.
  const Value *SV = cast<SrcValueSDNode>(Op.getOperand(2))->getValue();
  return DAG.getStore(Op.getOperand(0), DL, FI, Op.getOperand(1),
                      MachinePointerInfo(SV));
}

SDValue VAXTargetLowering::LowerDYNAMIC_STACKALLOC(SDValue Op,
                                                     SelectionDAG &DAG) const {
  SDValue Chain = Op.getOperand(0);
  SDValue Size = Op.getOperand(1);
  SDLoc DL(Op);

  Register SPReg = getStackPointerRegisterToSaveRestore();

  // Get a reference to the stack pointer.
  SDValue StackPointer = DAG.getCopyFromReg(Chain, DL, SPReg, MVT::i32);

  // Subtract the dynamic size from the actual stack size to
  // obtain the new stack size.
  SDValue Sub = DAG.getNode(ISD::SUB, DL, MVT::i32, StackPointer, Size);

  // The builder rounds Size to the target stack alignment, but preserves a
  // stronger alloca alignment here. Align the returned base down so the
  // allocation is valid even when the incoming SP is only stack-aligned.
  unsigned RequestedAlign = Op.getConstantOperandVal(2);
  unsigned StackAlign =
      DAG.getSubtarget().getFrameLowering()->getStackAlign().value();
  if (RequestedAlign > StackAlign)
    Sub = DAG.getNode(ISD::AND, DL, MVT::i32, Sub,
                      DAG.getSignedConstant(-static_cast<int64_t>(RequestedAlign),
                                            DL, MVT::i32));

  // The SUB result is the address of the newly allocated storage. VAX call
  // sequences allocate outgoing arguments below the current SP separately.
  SDValue CopyChain = DAG.getCopyToReg(Chain, DL, SPReg, Sub);

  SDValue Ops[2] = {Sub, CopyChain};
  return DAG.getMergeValues(Ops, DL);
}

SDValue VAXTargetLowering::LowerRETURNADDR(SDValue Op,
                                             SelectionDAG &DAG) const {
  MachineFunction &MF = DAG.getMachineFunction();
  MachineFrameInfo &MFI = MF.getFrameInfo();
  MFI.setReturnAddressIsTaken(true);

  EVT VT = Op.getValueType();
  SDLoc DL(Op);
  // CALLS and CALLG save the return PC at FP+16.
  SDValue FrameAddr = LowerFRAMEADDR(Op, DAG);
  SDValue Ptr = DAG.getNode(ISD::ADD, DL, VT, FrameAddr,
                            DAG.getIntPtrConstant(16, DL));
  return DAG.getLoad(VT, DL, DAG.getEntryNode(), Ptr, MachinePointerInfo());
}

SDValue VAXTargetLowering::LowerFRAMEADDR(SDValue Op,
                                            SelectionDAG &DAG) const {
  MachineFrameInfo &MFI = DAG.getMachineFunction().getFrameInfo();
  MFI.setFrameAddressIsTaken(true);

  EVT VT = Op.getValueType();
  SDLoc DL(Op);
  SDValue FrameAddr = DAG.getCopyFromReg(DAG.getEntryNode(), DL, VAX::FP, VT);
  unsigned Depth = Op.getConstantOperandVal(0);
  while (Depth--) {
    // The previous frame pointer is saved at FP+12.
    SDValue Ptr = DAG.getNode(ISD::ADD, DL, VT, FrameAddr,
                              DAG.getIntPtrConstant(12, DL));
    FrameAddr =
        DAG.getLoad(VT, DL, DAG.getEntryNode(), Ptr, MachinePointerInfo());
  }
  return FrameAddr;
}

SDValue VAXTargetLowering::LowerConstantPool(SDValue Op,
                                            SelectionDAG &DAG) const {
  SDLoc DL(Op);
  ConstantPoolSDNode *N = cast<ConstantPoolSDNode>(Op);
  EVT VT = Op.getValueType();
  SDValue TargetAddress =
      N->isMachineConstantPoolEntry()
          ? DAG.getTargetConstantPool(N->getMachineCPVal(), VT, N->getAlign(),
                                      N->getOffset(), N->getTargetFlags())
          : DAG.getTargetConstantPool(N->getConstVal(), VT, N->getAlign(),
                                      N->getOffset(), N->getTargetFlags());
  return DAG.getNode(VAXISD::WRAPPER, DL, VT, TargetAddress);
}

SDValue VAXTargetLowering::LowerGlobalAddress(SDValue Op,
                                              SelectionDAG &DAG) const {
  SDLoc DL(Op);
  const auto *GA = cast<GlobalAddressSDNode>(Op);
  const GlobalValue *GV = GA->getGlobal();
  EVT PtrVT = getPointerTy(DAG.getDataLayout());
  int64_t Offset = GA->getOffset();
  bool UseGOT =
      isPositionIndependent() && !getTargetMachine().shouldAssumeDSOLocal(GV);
  SDValue Symbol =
      DAG.getTargetGlobalAddress(GV, DL, PtrVT, UseGOT ? 0 : Offset,
                                 UseGOT ? VAXII::MO_GOT32 : VAXII::MO_NO_FLAG);
  SDValue Address = DAG.getNode(VAXISD::WRAPPER, DL, PtrVT, Symbol);
  // A dynamic GOT slot stores the address of the symbol itself. Emit an
  // ordinary displacement from that address for each distinct addend.
  if (UseGOT && Offset)
    Address = DAG.getNode(ISD::ADD, DL, PtrVT, Address,
                          DAG.getSignedConstant(Offset, DL, PtrVT));
  return Address;
}

SDValue VAXTargetLowering::LowerGlobalTLSAddress(SDValue Op,
                                                SelectionDAG &DAG,
                                                SDValue Chain) const {
  const auto *GA = cast<GlobalAddressSDNode>(Op);
  if (DAG.getTarget().useEmulatedTLS()) {
    if (Chain)
      report_fatal_error("native VAX TLS intrinsic used with emulated TLS");
    return LowerToTLSEmulatedModel(GA, DAG);
  }

  // Static non-PIC programs can resolve every TLS definition to a Variant I
  // offset. PIC objects select the requested model; local-dynamic can use a
  // general-dynamic descriptor without a separate module-base relocation.
  TLSModel::Model Model = isPositionIndependent()
                              ? DAG.getTarget().getTLSModel(GA->getGlobal())
                              : TLSModel::LocalExec;
  SDLoc DL(Op);
  bool LocalExec = Model == TLSModel::LocalExec;
  unsigned Flag = LocalExec ? VAXII::MO_TPREL32
                  : Model == TLSModel::InitialExec ? VAXII::MO_GOTTPREL32
                                                   : VAXII::MO_TLSGD32;
  // Each GOT entry describes the symbol itself. Apply a nonzero input offset
  // to the resolved address, never to a GOT entry or descriptor address.
  SDValue Symbol = DAG.getTargetGlobalAddress(
      GA->getGlobal(), DL, MVT::i32, LocalExec ? GA->getOffset() : 0, Flag);
  SDValue Address, OutChain;
  if (Model == TLSModel::GeneralDynamic || Model == TLSModel::LocalDynamic) {
    SDValue Descriptor = DAG.getNode(VAXISD::WRAPPER, DL, MVT::i32, Symbol);
    PointerType *PtrTy = PointerType::get(*DAG.getContext(), 0);
    ArgListTy Args;
    Args.emplace_back(Descriptor, PtrTy);
    CallLoweringInfo CLI(DAG);
    CLI.setDebugLoc(DL)
        .setChain(Chain ? Chain : DAG.getEntryNode())
        .setLibCallee(CallingConv::C, PtrTy,
                      DAG.getExternalSymbol("__tls_get_addr", MVT::i32),
                      std::move(Args));
    std::tie(Address, OutChain) = LowerCallTo(CLI);
  } else if (Chain) {
    Address = SDValue(DAG.getMachineNode(VAX::TLS_ADDR, DL, MVT::i32,
                                         MVT::Other, Symbol, Chain), 0);
    OutChain = Address.getValue(1);
  } else {
    Address = SDValue(DAG.getMachineNode(VAX::TLS_ADDR, DL, MVT::i32, Symbol), 0);
  }
  if (!LocalExec && GA->getOffset())
    Address = DAG.getNode(ISD::ADD, DL, MVT::i32, Address,
                          DAG.getSignedConstant(GA->getOffset(), DL, MVT::i32));
  if (Chain)
    return DAG.getMergeValues({Address, OutChain}, DL);
  return Address;
}

SDValue VAXTargetLowering::LowerBlockAddress(SDValue Op,
                                             SelectionDAG &DAG) const {
  SDLoc DL(Op);
  const BlockAddress *BA = cast<BlockAddressSDNode>(Op)->getBlockAddress();
  return DAG.getBlockAddress(BA, MVT::i32, true);
}

SDValue VAXTargetLowering::LowerJumpTable(SDValue Op,
                                            SelectionDAG &DAG) const {
  SDLoc DL(Op);
  JumpTableSDNode *JT = cast<JumpTableSDNode>(Op);
  EVT PointerVT = getPointerTy(DAG.getDataLayout());
  SDValue Table =
      DAG.getTargetJumpTable(JT->getIndex(), PointerVT, JT->getTargetFlags());
  return DAG.getNode(VAXISD::WRAPPER, DL, PointerVT, Table);
}

SDValue VAXTargetLowering::LowerSHL_PARTS(SDValue Op,
                                       SelectionDAG &DAG) const {
  SDLoc DL(Op);
  EVT VT = Op.getValueType();
  SDValue Lo = Op.getOperand(0), Hi = Op.getOperand(1);
  SDValue Amount = Op.getOperand(2);
  SDValue Zero = DAG.getConstant(0, DL, VT);
  SDValue One = DAG.getConstant(1, DL, VT);
  SDValue Bits = DAG.getConstant(32, DL, VT);
  SDValue Mask = DAG.getConstant(31, DL, VT);
  SDValue Count = DAG.getNode(ISD::AND, DL, VT, Amount, Mask);
  SDValue Reverse = DAG.getNode(ISD::SUB, DL, VT, Mask, Count);
  // Split the cross-word shift into two defined shifts, even for a zero count
  // where a single shift by 32 would produce poison.
  SDValue Carry = DAG.getNode(
      ISD::SRL, DL, VT, DAG.getNode(ISD::SRL, DL, VT, Lo, One), Reverse);
  SDValue SmallLo = DAG.getNode(ISD::SHL, DL, VT, Lo, Count);
  SDValue SmallHi = DAG.getNode(
      ISD::OR, DL, VT, DAG.getNode(ISD::SHL, DL, VT, Hi, Count), Carry);
  SDValue Large = DAG.getSetCC(DL, VT, Amount, Bits, ISD::SETUGE);
  SDValue Results[] = {DAG.getSelect(DL, VT, Large, Zero, SmallLo),
                       DAG.getSelect(DL, VT, Large, SmallLo, SmallHi)};
  return DAG.getMergeValues(Results, DL);
}

SDValue VAXTargetLowering::LowerSRL_PARTS(SDValue Op,
                                       SelectionDAG &DAG) const {
  SDLoc DL(Op);
  EVT VT = Op.getValueType();
  SDValue Lo = Op.getOperand(0), Hi = Op.getOperand(1);
  SDValue Amount = Op.getOperand(2);
  SDValue Zero = DAG.getConstant(0, DL, VT);
  SDValue One = DAG.getConstant(1, DL, VT);
  SDValue Bits = DAG.getConstant(32, DL, VT);
  SDValue Mask = DAG.getConstant(31, DL, VT);
  SDValue Count = DAG.getNode(ISD::AND, DL, VT, Amount, Mask);
  SDValue Reverse = DAG.getNode(ISD::SUB, DL, VT, Mask, Count);
  unsigned Right = Op.getOpcode() == ISD::SRA_PARTS ? ISD::SRA : ISD::SRL;
  SDValue Carry = DAG.getNode(
      ISD::SHL, DL, VT, DAG.getNode(ISD::SHL, DL, VT, Hi, One), Reverse);
  SDValue SmallLo = DAG.getNode(
      ISD::OR, DL, VT, DAG.getNode(ISD::SRL, DL, VT, Lo, Count), Carry);
  SDValue SmallHi = DAG.getNode(Right, DL, VT, Hi, Count);
  SDValue LargeHi = Right == ISD::SRA
                        ? DAG.getNode(ISD::SRA, DL, VT, Hi, Mask)
                        : Zero;
  SDValue Large = DAG.getSetCC(DL, VT, Amount, Bits, ISD::SETUGE);
  SDValue Results[] = {DAG.getSelect(DL, VT, Large, SmallHi, SmallLo),
                       DAG.getSelect(DL, VT, Large, LargeHi, SmallHi)};
  return DAG.getMergeValues(Results, DL);
}

// Helper function that checks if N is a null or all ones constant.
static inline bool isZeroOrAllOnes(SDValue N, bool AllOnes) {
  return AllOnes ? isAllOnesConstant(N) : isNullConstant(N);
}

// Return true if N is conditionally 0 or all ones.
// Detects these expressions where cc is an i1 value:
//
//   (select cc 0, y)   [AllOnes=0]
//   (select cc y, 0)   [AllOnes=0]
//   (zext cc)          [AllOnes=0]
//   (sext cc)          [AllOnes=0/1]
//   (select cc -1, y)  [AllOnes=1]
//   (select cc y, -1)  [AllOnes=1]
//
// * AllOnes determines whether to check for an all zero (AllOnes false) or an
//   all ones operand (AllOnes true).
// * Invert is set when N is the all zero/ones constant when CC is false.
// * OtherOp is set to the alternative value of N.
//
// For example, for (select cc X, Y) and AllOnes = 0 if:
// * X = 0, Invert = False and OtherOp = Y
// * Y = 0, Invert = True and OtherOp = X
static bool isConditionalZeroOrAllOnes(SDNode *N, bool AllOnes, SDValue &CC,
                                       bool &Invert, SDValue &OtherOp,
                                       SelectionDAG &DAG) {
  switch (N->getOpcode()) {
  default:
    return false;
  case ISD::SELECT: {
    CC = N->getOperand(0);
    SDValue N1 = N->getOperand(1);
    SDValue N2 = N->getOperand(2);
    if (isZeroOrAllOnes(N1, AllOnes)) {
      Invert = false;
      OtherOp = N2;
      return true;
    }
    if (isZeroOrAllOnes(N2, AllOnes)) {
      Invert = true;
      OtherOp = N1;
      return true;
    }
    return false;
  }
  case ISD::ZERO_EXTEND: {
    // (zext cc) can never be the all ones value.
    if (AllOnes)
      return false;
    CC = N->getOperand(0);
    if (CC.getValueType() != MVT::i1)
      return false;
    SDLoc dl(N);
    EVT VT = N->getValueType(0);
    OtherOp = DAG.getConstant(1, dl, VT);
    Invert = true;
    return true;
  }
  case ISD::SIGN_EXTEND: {
    CC = N->getOperand(0);
    if (CC.getValueType() != MVT::i1)
      return false;
    SDLoc dl(N);
    EVT VT = N->getValueType(0);
    Invert = !AllOnes;
    if (AllOnes)
      // When looking for an AllOnes constant, N is an sext, and the 'other'
      // value is 0.
      OtherOp = DAG.getConstant(0, dl, VT);
    else
      OtherOp = DAG.getAllOnesConstant(dl, VT);
    return true;
  }
  }
}

// Combine a constant select operand into its use:
//
//   (add (select cc, 0, c), x)  -> (select cc, x, (add, x, c))
//   (sub x, (select cc, 0, c))  -> (select cc, x, (sub, x, c))
//   (and (select cc, -1, c), x) -> (select cc, x, (and, x, c))  [AllOnes=1]
//   (or  (select cc, 0, c), x)  -> (select cc, x, (or, x, c))
//   (xor (select cc, 0, c), x)  -> (select cc, x, (xor, x, c))
//
// The transform is rejected if the select doesn't have a constant operand that
// is null, or all ones when AllOnes is set.
//
// Also recognize sext/zext from i1:
//
//   (add (zext cc), x) -> (select cc (add x, 1), x)
//   (add (sext cc), x) -> (select cc (add x, -1), x)
//
// These transformations eventually create predicated instructions.
static SDValue combineSelectAndUse(SDNode *N, SDValue Slct, SDValue OtherOp,
                                   TargetLowering::DAGCombinerInfo &DCI,
                                   bool AllOnes) {
  SelectionDAG &DAG = DCI.DAG;
  EVT VT = N->getValueType(0);
  SDValue NonConstantVal;
  SDValue CCOp;
  bool SwapSelectOps;
  if (!isConditionalZeroOrAllOnes(Slct.getNode(), AllOnes, CCOp, SwapSelectOps,
                                  NonConstantVal, DAG))
    return SDValue();

  // Leave constant-arm selects in the generic combiner's canonical form.
  // In particular, (add (zext cc), -1) must not become (select cc, 0, -1):
  // generic folding turns that select into (sext (not cc)), then back to add.
  if (isa<ConstantSDNode>(OtherOp) && isa<ConstantSDNode>(NonConstantVal))
    return SDValue();

  // Slct is now know to be the desired identity constant when CC is true.
  SDValue TrueVal = OtherOp;
  SDValue FalseVal =
      DAG.getNode(N->getOpcode(), SDLoc(N), VT, OtherOp, NonConstantVal);
  // Unless SwapSelectOps says CC should be false.
  if (SwapSelectOps)
    std::swap(TrueVal, FalseVal);

  return DAG.getNode(ISD::SELECT, SDLoc(N), VT, CCOp, TrueVal, FalseVal);
}

// Attempt combineSelectAndUse on each operand of a commutative operator N.
static SDValue
combineSelectAndUseCommutative(SDNode *N, TargetLowering::DAGCombinerInfo &DCI,
                               bool AllOnes) {
  SDValue N0 = N->getOperand(0);
  SDValue N1 = N->getOperand(1);
  if (N0.getNode()->hasOneUse())
    if (SDValue Result = combineSelectAndUse(N, N0, N1, DCI, AllOnes))
      return Result;
  if (N1.getNode()->hasOneUse())
    if (SDValue Result = combineSelectAndUse(N, N1, N0, DCI, AllOnes))
      return Result;
  return SDValue();
}

// PerformSUBCombine - Target-specific dag combine xforms for ISD::SUB.
static SDValue PerformSUBCombine(SDNode *N,
                                 TargetLowering::DAGCombinerInfo &DCI) {
  SDValue N0 = N->getOperand(0);
  SDValue N1 = N->getOperand(1);

  // fold (sub x, (select cc, 0, c)) -> (select cc, x, (sub, x, c))
  if (N1.getNode()->hasOneUse())
    if (SDValue Result = combineSelectAndUse(N, N1, N0, DCI, /*AllOnes=*/false))
      return Result;

  return SDValue();
}

SDValue VAXTargetLowering::PerformDAGCombine(SDNode *N,
                                               DAGCombinerInfo &DCI) const {
  switch (N->getOpcode()) {
  default:
    break;
  case ISD::ADD:
  case ISD::OR:
  case ISD::XOR:
    return combineSelectAndUseCommutative(N, DCI, /*AllOnes=*/false);
  case ISD::AND:
    return combineSelectAndUseCommutative(N, DCI, /*AllOnes=*/true);
  case ISD::SUB:
    return PerformSUBCombine(N, DCI);
  }

  return SDValue();
}

void VAXTargetLowering::computeKnownBitsForTargetNode(
    const SDValue Op, KnownBits &Known, const APInt &DemandedElts,
    const SelectionDAG &DAG, unsigned Depth) const {
  // No target nodes carry data bits (CALL/RET_GLUE/BR_CC/SET_FLAG only).
}

MachineBasicBlock *
VAXTargetLowering::EmitInstrWithCustomInserter(MachineInstr &MI,
                                               MachineBasicBlock *MBB) const {
  assert(MI.getOpcode() == VAX::SELECT_CC);
  MachineFunction &MF = *MBB->getParent();
  const TargetInstrInfo &TII = *MF.getSubtarget().getInstrInfo();
  DebugLoc DL = MI.getDebugLoc();
  Register LHS = MI.getOperand(1).getReg(), RHS = MI.getOperand(2).getReg();
  unsigned Branch;
  switch (MI.getOperand(5).getImm()) {
  case ISD::SETEQ:
    Branch = VAX::BEQL;
    break;
  case ISD::SETNE:
    Branch = VAX::BNEQ;
    break;
  case ISD::SETLT:
    Branch = VAX::BLSS;
    break;
  case ISD::SETLE:
    Branch = VAX::BLEQ;
    break;
  case ISD::SETGT:
    Branch = VAX::BGTR;
    break;
  case ISD::SETGE:
    Branch = VAX::BGEQ;
    break;
  case ISD::SETULT:
    Branch = VAX::BLSSU;
    break;
  case ISD::SETUGE:
    Branch = VAX::BGEQU;
    break;
  case ISD::SETUGT:
    Branch = VAX::BLSSU;
    std::swap(LHS, RHS);
    break;
  case ISD::SETULE:
    Branch = VAX::BGEQU;
    std::swap(LHS, RHS);
    break;
  default:
    llvm_unreachable("unexpected integer select condition");
  }
  auto *FalseBB = MF.CreateMachineBasicBlock(MBB->getBasicBlock());
  auto *SinkBB = MF.CreateMachineBasicBlock(MBB->getBasicBlock());
  auto Next = std::next(MBB->getIterator());
  MF.insert(Next, FalseBB);
  MF.insert(Next, SinkBB);
  // A select can be scheduled while a CALLS argument frame is active.
  unsigned CallFrameSize = TII.getCallFrameSizeAt(MI);
  FalseBB->setCallFrameSize(CallFrameSize);
  SinkBB->setCallFrameSize(CallFrameSize);
  SinkBB->splice(SinkBB->begin(), MBB, std::next(MI.getIterator()), MBB->end());
  SinkBB->transferSuccessorsAndUpdatePHIs(MBB);
  MBB->addSuccessor(FalseBB);
  MBB->addSuccessor(SinkBB);
  FalseBB->addSuccessor(SinkBB);
  BuildMI(*MBB, MI, DL, TII.get(VAX::CMPL)).addReg(LHS).addReg(RHS);
  BuildMI(*MBB, MI, DL, TII.get(Branch)).addMBB(SinkBB);
  BuildMI(*SinkBB, SinkBB->begin(), DL, TII.get(TargetOpcode::PHI),
          MI.getOperand(0).getReg())
      .addReg(MI.getOperand(3).getReg())
      .addMBB(MBB)
      .addReg(MI.getOperand(4).getReg())
      .addMBB(FalseBB);
  MI.eraseFromParent();
  return SinkBB;
}
