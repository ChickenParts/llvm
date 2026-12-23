//===-- X86SelectionDAGInfo.cpp - X86 SelectionDAG Info -------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// This file implements the X86SelectionDAGInfo class.
//
//===----------------------------------------------------------------------===//

#include "X86SelectionDAGInfo.h"
#include "X86InstrInfo.h"
#include "X86RegisterInfo.h"
#include "X86Subtarget.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/Analysis/ValueTracking.h"
#include "llvm/CodeGen/MachineFrameInfo.h"
#include "llvm/CodeGen/PseudoSourceValue.h"
#include "llvm/CodeGen/SelectionDAG.h"
#include "llvm/CodeGen/TargetLowering.h"
#include "llvm/IR/Instructions.h"

#define GET_SDNODE_DESC
#include "X86GenSDNodeInfo.inc"

using namespace llvm;

#define DEBUG_TYPE "x86-selectiondag-info"

static constexpr uint64_t IA16MinRepmovCopySize = 8;
static constexpr uint64_t IA16MaxNearCopySize = 65535;
X86SelectionDAGInfo::X86SelectionDAGInfo()
    : SelectionDAGGenTargetInfo(X86GenSDNodeInfo) {}

const char *X86SelectionDAGInfo::getTargetNodeName(unsigned Opcode) const {
#define NODE_NAME_CASE(NODE)                                                   \
  case X86ISD::NODE:                                                           \
    return "X86ISD::" #NODE;

  // These nodes don't have corresponding entries in *.td files yet.
  switch (static_cast<X86ISD::NodeType>(Opcode)) {
    NODE_NAME_CASE(POP_FROM_X87_REG)
    NODE_NAME_CASE(GlobalBaseReg)
    NODE_NAME_CASE(LCMPXCHG16_SAVE_RBX_DAG)
    NODE_NAME_CASE(PCMPESTR)
    NODE_NAME_CASE(PCMPISTR)
    NODE_NAME_CASE(MGATHER)
    NODE_NAME_CASE(MSCATTER)
    NODE_NAME_CASE(AESENCWIDE128KL)
    NODE_NAME_CASE(AESDECWIDE128KL)
    NODE_NAME_CASE(AESENCWIDE256KL)
    NODE_NAME_CASE(AESDECWIDE256KL)
    NODE_NAME_CASE(IA16_ASM_ADDRESS)
  }
#undef NODE_NAME_CASE

  return SelectionDAGGenTargetInfo::getTargetNodeName(Opcode);
}

bool X86SelectionDAGInfo::isTargetMemoryOpcode(unsigned Opcode) const {
  // These nodes don't have corresponding entries in *.td files yet.
  if (Opcode >= X86ISD::FIRST_MEMORY_OPCODE &&
      Opcode <= X86ISD::LAST_MEMORY_OPCODE)
    return true;

  return SelectionDAGGenTargetInfo::isTargetMemoryOpcode(Opcode);
}

bool X86SelectionDAGInfo::shouldEmitTargetCodeForMemcpyBeforeGeneric(
    const SelectionDAG &DAG, SDValue Size, bool isVolatile) const {
  const X86Subtarget &Subtarget =
      DAG.getMachineFunction().getSubtarget<X86Subtarget>();
  const ConstantSDNode *ConstantSize = dyn_cast<ConstantSDNode>(Size);
  return Subtarget.isIA16() && !isVolatile &&
         DAG.getMachineFunction().getFunction().hasMinSize() && ConstantSize &&
         Size.getValueType() == MVT::i16 &&
         ConstantSize->getZExtValue() >= IA16MinRepmovCopySize &&
         ConstantSize->getZExtValue() <= IA16MaxNearCopySize;
}

void X86SelectionDAGInfo::verifyTargetNode(const SelectionDAG &DAG,
                                           const SDNode *N) const {
  SelectionDAGGenTargetInfo::verifyTargetNode(DAG, N);

  switch (N->getOpcode()) {
  default:
    break;
  case X86ISD::CALL:
  case X86ISD::TC_RETURN:
  case X86ISD::TC_RETURN_GLOBALADDR: {
    // The call target is an integer whose width depends on both the
    // subtarget and on how the callee is addressed:
    //  * A direct call to a GlobalAddress/ExternalSymbol is i32 on the
    //    x32 ABI (as well as plain 32-bit mode) and i64 under LP64.
    //  * Anything else (register, folded load, or RIP-relative CFGuard call)
    //    uses the register width the subtarget executes in, i.e. i64 whenever
    //    the subtarget runs in 64-bit mode (including x32) and i32 otherwise.
    const X86Subtarget &Subtarget =
        DAG.getMachineFunction().getSubtarget<X86Subtarget>();
    SDValue Target = N->getOperand(1);
    bool IsDirect =
        isa<GlobalAddressSDNode>(Target) || isa<ExternalSymbolSDNode>(Target);
    bool WantI64 =
        IsDirect ? Subtarget.isTarget64BitLP64() : Subtarget.is64Bit();
    EVT ExpectedVT = Subtarget.isIA16() ? MVT::i16
                                       : WantI64 ? MVT::i64 : MVT::i32;
    EVT VT = Target.getValueType();
    if (VT != ExpectedVT)
      report_fatal_error("invalid node: " + Twine(N->getOperationName(&DAG)) +
                         " operand #1 must have type " +
                         ExpectedVT.getEVTString() + ", but has type " +
                         VT.getEVTString());
    break;
  }
  case X86ISD::Wrapper:
  case X86ISD::WrapperRIP: {
    const X86Subtarget &Subtarget =
        DAG.getMachineFunction().getSubtarget<X86Subtarget>();
    EVT VT = N->getValueType(0);
    EVT PtrVT = DAG.getTargetLoweringInfo().getPointerTy(DAG.getDataLayout());
    // IA-16 far addresses are assembled from individual 16-bit words.
    if (VT != PtrVT &&
        !(Subtarget.isIA16() && N->getOpcode() == X86ISD::Wrapper &&
          VT == MVT::i16))
      report_fatal_error("invalid node: " + Twine(N->getOperationName(&DAG)) +
                         " has invalid wrapper address type " +
                         VT.getEVTString());
    break;
  }
  case X86ISD::SETCC_CARRY: {
    // SETCC_CARRY materializes CF as 0/-1, so the condition must be COND_B.
    auto *CC = dyn_cast<ConstantSDNode>(N->getOperand(0));
    if (!CC || CC->getZExtValue() != X86::COND_B)
      report_fatal_error("invalid node: " + Twine(N->getOperationName(&DAG)) +
                         " operand #0 must be X86::COND_B");
    break;
  }
  }
}

/// Returns the best type to use with repmovs/repstos depending on alignment.
static MVT getOptimalRepType(const X86Subtarget &Subtarget, Align Alignment) {
  uint64_t Align = Alignment.value();
  assert((Align != 0) && "Align is normalized");
  assert(isPowerOf2_64(Align) && "Align is a power of 2");
  switch (Align) {
  case 1:
    return MVT::i8;
  case 2:
    return MVT::i16;
  case 4:
    return MVT::i32;
  default:
    return Subtarget.is64Bit() ? MVT::i64 : MVT::i32;
  }
}

bool X86SelectionDAGInfo::isBaseRegConflictPossible(
    SelectionDAG &DAG, ArrayRef<MCPhysReg> ClobberSet) const {
  // We cannot use TRI->hasBasePointer() until *after* we select all basic
  // blocks.  Legalization may introduce new stack temporaries with large
  // alignment requirements.  Fall back to generic code if there are any
  // dynamic stack adjustments (hopefully rare) and the base pointer would
  // conflict if we had to use it.
  MachineFrameInfo &MFI = DAG.getMachineFunction().getFrameInfo();
  if (!MFI.hasVarSizedObjects() && !MFI.hasOpaqueSPAdjustment())
    return false;

  const X86RegisterInfo *TRI = static_cast<const X86RegisterInfo *>(
      DAG.getSubtarget().getRegisterInfo());
  return llvm::is_contained(ClobberSet, TRI->getBaseRegister());
}

/// Emit a single REP STOSB instruction for a particular constant size.
static SDValue emitRepstos(const X86Subtarget &Subtarget, SelectionDAG &DAG,
                           const SDLoc &dl, SDValue Chain, SDValue Dst,
                           SDValue Val, SDValue Size, MVT AVT,
                           SDValue InGlue = SDValue()) {
  const bool Use64BitRegs = Subtarget.isTarget64BitLP64();
  unsigned AX = X86::AL;
  switch (AVT.getSizeInBits()) {
  case 8:
    AX = X86::AL;
    break;
  case 16:
    AX = X86::AX;
    break;
  case 32:
    AX = X86::EAX;
    break;
  default:
    AX = X86::RAX;
    break;
  }

  const unsigned CX = Subtarget.isIA16()
                          ? X86::CX
                          : (Use64BitRegs ? X86::RCX : X86::ECX);
  const unsigned DI = Subtarget.isIA16()
                          ? X86::DI
                          : (Use64BitRegs ? X86::RDI : X86::EDI);

  Chain = DAG.getCopyToReg(Chain, dl, AX, Val, InGlue);
  InGlue = Chain.getValue(1);
  Chain = DAG.getCopyToReg(Chain, dl, CX, Size, InGlue);
  InGlue = Chain.getValue(1);
  Chain = DAG.getCopyToReg(Chain, dl, DI, Dst, InGlue);
  InGlue = Chain.getValue(1);

  SDVTList Tys = DAG.getVTList(MVT::Other, MVT::Glue);
  SDValue Ops[] = {Chain, DAG.getValueType(AVT), InGlue};
  return DAG.getNode(X86ISD::REP_STOS, dl, Tys, Ops);
}

/// Emit a single REP STOSB instruction for a particular constant size.
static SDValue emitRepstosB(const X86Subtarget &Subtarget, SelectionDAG &DAG,
                            const SDLoc &dl, SDValue Chain, SDValue Dst,
                            SDValue Val, uint64_t Size) {
  return emitRepstos(Subtarget, DAG, dl, Chain, Dst, Val,
                     DAG.getIntPtrConstant(Size, dl), MVT::i8);
}

/// Returns a REP STOS instruction, possibly with a few load/stores to implement
/// a constant size memory set. In some cases where we know REP MOVS is
/// inefficient we return an empty SDValue so the calling code can either
/// generate a store sequence or call the runtime memset function.
static SDValue emitConstantSizeRepstos(SelectionDAG &DAG,
                                       const X86Subtarget &Subtarget,
                                       const SDLoc &dl, SDValue Chain,
                                       SDValue Dst, SDValue Val, uint64_t Size,
                                       EVT SizeVT, Align Alignment,
                                       bool isVolatile, bool AlwaysInline,
                                       MachinePointerInfo DstPtrInfo) {
  /// In case we optimize for size, we use repstosb even if it's less efficient
  /// so we can save the loads/stores of the leftover.
  if (DAG.getMachineFunction().getFunction().hasMinSize()) {
    if (auto *ValC = dyn_cast<ConstantSDNode>(Val)) {
      // Special case 0 because otherwise we get large literals,
      // which causes larger encoding.
      if ((Size & 31) == 0 && (ValC->getZExtValue() & 255) == 0) {
        MVT BlockType = MVT::i32;
        const uint64_t BlockBits = BlockType.getSizeInBits();
        const uint64_t BlockBytes = BlockBits / 8;
        const uint64_t BlockCount = Size / BlockBytes;

        Val = DAG.getConstant(0, dl, BlockType);
        // repstosd is same size as repstosb
        return emitRepstos(Subtarget, DAG, dl, Chain, Dst, Val,
                           DAG.getIntPtrConstant(BlockCount, dl), BlockType);
      }
    }
    return emitRepstosB(Subtarget, DAG, dl, Chain, Dst, Val, Size);
  }

  if (Size > Subtarget.getMaxInlineSizeThreshold())
    return SDValue();

  // If not DWORD aligned or size is more than the threshold, call the library.
  // The libc version is likely to be faster for these cases. It can use the
  // address value and run time information about the CPU.
  if (Alignment < Align(4))
    return SDValue();

  MVT BlockType = MVT::i8;
  uint64_t BlockCount = Size;
  uint64_t BytesLeft = 0;

  SDValue OriginalVal = Val;
  if (auto *ValC = dyn_cast<ConstantSDNode>(Val)) {
    BlockType = getOptimalRepType(Subtarget, Alignment);
    uint64_t Value = ValC->getZExtValue() & 255;
    const uint64_t BlockBits = BlockType.getSizeInBits();

    if (BlockBits >= 16)
      Value = (Value << 8) | Value;

    if (BlockBits >= 32)
      Value = (Value << 16) | Value;

    if (BlockBits >= 64)
      Value = (Value << 32) | Value;

    const uint64_t BlockBytes = BlockBits / 8;
    BlockCount = Size / BlockBytes;
    BytesLeft = Size % BlockBytes;
    Val = DAG.getConstant(Value, dl, BlockType);
  }

  SDValue RepStos =
      emitRepstos(Subtarget, DAG, dl, Chain, Dst, Val,
                  DAG.getIntPtrConstant(BlockCount, dl), BlockType);
  /// RepStos can process the whole length.
  if (BytesLeft == 0)
    return RepStos;

  // Handle the last 1 - 7 bytes.
  SmallVector<SDValue, 4> Results;
  Results.push_back(RepStos);
  unsigned Offset = Size - BytesLeft;
  EVT AddrVT = Dst.getValueType();

  Results.push_back(
      DAG.getMemset(Chain, dl,
                    DAG.getNode(ISD::ADD, dl, AddrVT, Dst,
                                DAG.getConstant(Offset, dl, AddrVT)),
                    OriginalVal, DAG.getConstant(BytesLeft, dl, SizeVT),
                    Alignment, isVolatile, AlwaysInline,
                    /* CI */ nullptr, DstPtrInfo.getWithOffset(Offset)));

  return DAG.getNode(ISD::TokenFactor, dl, MVT::Other, Results);
}

static SDValue emitIA16ConstantSizeRepstos(
    SelectionDAG &DAG, const X86Subtarget &Subtarget, const SDLoc &dl,
    SDValue Chain, SDValue Dst, SDValue Val, uint64_t Size, Align Alignment,
    bool IsVolatile, MachinePointerInfo DstPtrInfo);

SDValue X86SelectionDAGInfo::EmitTargetCodeForMemset(
    SelectionDAG &DAG, const SDLoc &dl, SDValue Chain, SDValue Dst, SDValue Val,
    SDValue Size, Align Alignment, bool isVolatile, bool AlwaysInline,
    bool &IsTailCall, MachinePointerInfo DstPtrInfo) const {
  IsTailCall = false;
  const X86Subtarget &Subtarget =
      DAG.getMachineFunction().getSubtarget<X86Subtarget>();
  if (Subtarget.isIA16()) {
    const auto *ConstantSize = dyn_cast<ConstantSDNode>(Size);
    if (!ConstantSize)
      return SDValue();
    const MCPhysReg Clobbers[] = {X86::AX, X86::CX, X86::DI};
    if (isBaseRegConflictPossible(DAG, Clobbers))
      return SDValue();
    return emitIA16ConstantSizeRepstos(
        DAG, Subtarget, dl, Chain, Dst, Val, ConstantSize->getZExtValue(),
        Alignment, isVolatile, DstPtrInfo);
  }
  if (Subtarget.is16Bit())
    return SDValue();

  // If to a segment-relative address space, use the default lowering.
  if (DstPtrInfo.getAddrSpace() >= 256)
    return SDValue();

  // REP STOS uses EDI on x86-32. Fall back if the user reserved EDI, so the
  // generic expander can avoid emitting REP STOS.
  if (!Subtarget.is64Bit() && Subtarget.isRegisterReservedByUser(X86::EDI))
    return SDValue();

  // If the base register might conflict with our physical registers, bail out.
  const MCPhysReg ClobberSet[] = {X86::RCX, X86::RAX, X86::RDI,
                                  X86::ECX, X86::EAX, X86::EDI};
  if (isBaseRegConflictPossible(DAG, ClobberSet))
    return SDValue();

  ConstantSDNode *ConstantSize = dyn_cast<ConstantSDNode>(Size);
  if (!ConstantSize)
    return SDValue();

  return emitConstantSizeRepstos(
      DAG, Subtarget, dl, Chain, Dst, Val, ConstantSize->getZExtValue(),
      Size.getValueType(), Alignment, isVolatile, AlwaysInline, DstPtrInfo);
}

/// Emit a single REP MOVS{B,W,D,Q} instruction.
static SDValue emitRepmovs(const X86Subtarget &Subtarget, SelectionDAG &DAG,
                           const SDLoc &dl, SDValue Chain, SDValue Dst,
                           SDValue Src, SDValue Size, MVT AVT,
                           SDValue InGlue = SDValue()) {
  const bool Use64BitRegs = Subtarget.isTarget64BitLP64();
  const unsigned CX = Subtarget.isIA16()
                          ? X86::CX
                          : (Use64BitRegs ? X86::RCX : X86::ECX);
  const unsigned DI = Subtarget.isIA16()
                          ? X86::DI
                          : (Use64BitRegs ? X86::RDI : X86::EDI);
  const unsigned SI = Subtarget.isIA16()
                          ? X86::SI
                          : (Use64BitRegs ? X86::RSI : X86::ESI);

  Chain = DAG.getCopyToReg(Chain, dl, CX, Size, InGlue);
  InGlue = Chain.getValue(1);
  Chain = DAG.getCopyToReg(Chain, dl, DI, Dst, InGlue);
  InGlue = Chain.getValue(1);
  Chain = DAG.getCopyToReg(Chain, dl, SI, Src, InGlue);
  InGlue = Chain.getValue(1);

  SDVTList Tys = DAG.getVTList(MVT::Other, MVT::Glue);
  SDValue Ops[] = {Chain, DAG.getValueType(AVT), InGlue};
  return DAG.getNode(X86ISD::REP_MOVS, dl, Tys, Ops);
}

/// Return the segment used by a near IA-16 pointer. Generic pointers normally
/// address DS, but Clang casts automatic objects from their SS address space to
/// the generic pointer type when forming a memcpy. Preserve that provenance so
/// REP MOVSW reads and writes the same segments as ordinary loads and stores.
static bool getIA16PointerSegment(const MachinePointerInfo &PtrInfo,
                                  unsigned &Segment) {
  if (PtrInfo.getAddrSpace() == 2) {
    Segment = X86::SS;
    return true;
  }
  if (PtrInfo.getAddrSpace() != 0)
    return false;

  if (const PseudoSourceValue *PSV =
          dyn_cast_if_present<const PseudoSourceValue *>(PtrInfo.V)) {
    if (PSV->isStack() || PSV->kind() == PseudoSourceValue::FixedStack) {
      Segment = X86::SS;
      return true;
    }
  }

  bool HasStackObject = false;
  bool HasDataObject = false;
  if (const Value *V = dyn_cast_if_present<const Value *>(PtrInfo.V)) {
    SmallVector<const Value *, 4> Objects;
    getUnderlyingObjects(V, Objects);
    for (const Value *Object : Objects) {
      if (!Object->getType()->isPointerTy())
        return false;
      unsigned AddrSpace = Object->getType()->getPointerAddressSpace();
      if (const auto *AI = dyn_cast<AllocaInst>(Object))
        AddrSpace = AI->getAddressSpace();
      if (AddrSpace == 2)
        HasStackObject = true;
      else if (AddrSpace == 0)
        HasDataObject = true;
      else
        return false;
    }
  } else {
    // A pointer argument or unknown generic pointer follows the near data
    // pointer convention and therefore addresses DS.
    HasDataObject = true;
  }

  // A select or PHI can combine a generic data pointer with a stack pointer
  // that was cast to the generic type. Its segment cannot be represented by a
  // single REP MOVS setup, so leave that copy to the ordinary expander.
  if (HasStackObject == HasDataObject)
    return false;

  Segment = HasStackObject ? X86::SS : X86::DS;
  return true;
}

/// Native 8086 string stores use ES:DI and CX. Preserve the caller's ES and
/// derive the destination segment from pointer provenance, including SS locals.
static SDValue emitIA16ConstantSizeRepstos(
    SelectionDAG &DAG, const X86Subtarget &Subtarget, const SDLoc &dl,
    SDValue Chain, SDValue Dst, SDValue Val, uint64_t Size, Align Alignment,
    bool IsVolatile, MachinePointerInfo DstPtrInfo) {
  if (!DAG.getMachineFunction().getFunction().hasMinSize() || IsVolatile ||
      Size < 16 || Size > 65535 || Dst.getValueType() != MVT::i16)
    return SDValue();
  unsigned Segment;
  if (!getIA16PointerSegment(DstPtrInfo, Segment))
    return SDValue();

  const auto *Byte = dyn_cast<ConstantSDNode>(Val);
  const bool IsZeroFill = Byte && (Byte->getZExtValue() & 255) == 0;
  // IA-16 permits odd-address word accesses in valid objects. Use STOSW for
  // even zero fills even when the pointer's alignment is only known to be one
  // byte.
  const bool UseWords = Byte &&
                        (Alignment >= Align(2) || (IsZeroFill && !(Size & 1)));
  MVT StoreVT = UseWords ? MVT::i16 : MVT::i8;
  SDValue Fill = UseWords
                     ? DAG.getConstant((Byte->getZExtValue() & 255) * 0x101,
                                       dl, MVT::i16)
                     : Val;
  SDValue SavedES = DAG.getCopyFromReg(Chain, dl, X86::ES, MVT::i16);
  Chain = DAG.getCopyToReg(SavedES.getValue(1), dl, X86::ES,
                           DAG.getRegister(Segment, MVT::i16));
  SDVTList CLDTys = DAG.getVTList(MVT::Other, MVT::Glue);
  SDValue CLDOps[] = {Chain};
  SDNode *CLD = DAG.getMachineNode(X86::CLD, dl, CLDTys, CLDOps);
  Chain = emitRepstos(Subtarget, DAG, dl, SDValue(CLD, 0), Dst, Fill,
                      DAG.getConstant(UseWords ? Size / 2 : Size, dl, MVT::i16),
                      StoreVT, SDValue(CLD, 1));
  Chain = DAG.getCopyToReg(Chain, dl, X86::ES, SavedES);
  if (UseWords && (Size & 1)) {
    SDValue Tail = DAG.getObjectPtrOffset(dl, Dst, TypeSize::getFixed(Size - 1));
    Chain = DAG.getStore(Chain, dl, Val, Tail,
                         DstPtrInfo.getWithOffset(Size - 1), Align(1));
  }
  return Chain;
}

/// Lower a constant, non-volatile, minimum-size IA-16 memcpy to word string
/// moves. MOVS always reads DS:SI and writes ES:DI; temporarily set those
/// segments to match the pointer provenance and restore their original values.
static SDValue emitIA16ConstantSizeRepmov(
    SelectionDAG &DAG, const X86Subtarget &Subtarget, const SDLoc &dl,
    SDValue Chain, SDValue Dst, SDValue Src, uint64_t Size, EVT SizeVT,
    Align DstAlign, Align SrcAlign, bool isVolatile,
    MachinePointerInfo DstPtrInfo, MachinePointerInfo SrcPtrInfo) {
  if (!DAG.getMachineFunction().getFunction().hasMinSize() || isVolatile ||
      Size < IA16MinRepmovCopySize || Size > IA16MaxNearCopySize ||
      Dst.getValueType() != MVT::i16 ||
      Src.getValueType() != MVT::i16 || SizeVT != MVT::i16)
    return SDValue();

  unsigned DstSegment;
  unsigned SrcSegment;
  if (!getIA16PointerSegment(DstPtrInfo, DstSegment) ||
      !getIA16PointerSegment(SrcPtrInfo, SrcSegment))
    return SDValue();

  // The segment values must stay live across the string instruction, which
  // clobbers CX, DI, and SI. The X86 register info lowers segment-to-segment
  // copies through balanced pushes and pops on 8086, without borrowing a GPR.
  SDValue SavedES = DAG.getCopyFromReg(Chain, dl, X86::ES, MVT::i16);
  Chain = SavedES.getValue(1);
  SDValue SavedDS;
  if (SrcSegment == X86::SS) {
    SavedDS = DAG.getCopyFromReg(Chain, dl, X86::DS, MVT::i16);
    Chain = SavedDS.getValue(1);
  }

  // Set ES before changing DS so a stack-to-data copy still targets the
  // original data segment. For a stack source, temporarily make DS equal SS;
  // this avoids a segment-override prefix on the 8086 string instruction.
  Chain = DAG.getCopyToReg(Chain, dl, X86::ES,
                           DAG.getRegister(DstSegment, MVT::i16));
  if (SrcSegment == X86::SS)
    Chain = DAG.getCopyToReg(Chain, dl, X86::DS,
                             DAG.getRegister(X86::SS, MVT::i16));

  // The IA-16 C ABI does not promise DF is clear on entry. Make REP MOVSW's
  // forward direction explicit and visible in the chain.
  SDVTList CLDTys = DAG.getVTList(MVT::Other, MVT::Glue);
  SDValue CLDOps[] = {Chain};
  SDNode *CLD = DAG.getMachineNode(X86::CLD, dl, CLDTys, CLDOps);
  Chain = SDValue(CLD, 0);

  const uint64_t WordCount = Size / 2;
  SDValue RepMovs = emitRepmovs(Subtarget, DAG, dl, Chain, Dst, Src,
                                DAG.getIntPtrConstant(WordCount, dl), MVT::i16,
                                SDValue(CLD, 1));
  Chain = RepMovs;

  if (SrcSegment == X86::SS)
    Chain = DAG.getCopyToReg(Chain, dl, X86::DS, SavedDS);
  Chain = DAG.getCopyToReg(Chain, dl, X86::ES, SavedES);

  const uint64_t BytesLeft = Size % 2;
  if (!BytesLeft)
    return Chain;

  // Keep the final odd byte in the generic expander. Restore DS and ES first
  // so the tail uses the same segment-qualified memory accesses as before.
  unsigned Offset = Size - BytesLeft;
  Align DstTailAlign = commonAlignment(DstAlign, Offset);
  Align SrcTailAlign = commonAlignment(SrcAlign, Offset);
  EVT DstVT = Dst.getValueType();
  EVT SrcVT = Src.getValueType();
  return DAG.getMemcpy(
      Chain, dl,
      DAG.getNode(ISD::ADD, dl, DstVT, Dst,
                  DAG.getConstant(Offset, dl, DstVT)),
      DAG.getNode(ISD::ADD, dl, SrcVT, Src,
                  DAG.getConstant(Offset, dl, SrcVT)),
      DAG.getConstant(BytesLeft, dl, SizeVT), DstTailAlign, SrcTailAlign,
      isVolatile,
      /*AlwaysInline=*/true, /*CI=*/nullptr, std::nullopt,
      DstPtrInfo.getWithOffset(Offset), SrcPtrInfo.getWithOffset(Offset));
}

/// Emit a single REP MOVSB instruction for a particular constant size.
static SDValue emitRepmovsB(const X86Subtarget &Subtarget, SelectionDAG &DAG,
                            const SDLoc &dl, SDValue Chain, SDValue Dst,
                            SDValue Src, uint64_t Size) {
  return emitRepmovs(Subtarget, DAG, dl, Chain, Dst, Src,
                     DAG.getIntPtrConstant(Size, dl), MVT::i8);
}

/// Returns a REP MOVS instruction, possibly with a few load/stores to implement
/// a constant size memory copy. In some cases where we know REP MOVS is
/// inefficient we return an empty SDValue so the calling code can either
/// generate a load/store sequence or call the runtime memcpy function.
static SDValue emitConstantSizeRepmov(
    SelectionDAG &DAG, const X86Subtarget &Subtarget, const SDLoc &dl,
    SDValue Chain, SDValue Dst, SDValue Src, uint64_t Size, EVT SizeVT,
    Align Alignment, bool isVolatile, bool AlwaysInline,
    MachinePointerInfo DstPtrInfo, MachinePointerInfo SrcPtrInfo) {
  /// In case we optimize for size, we use repmovsb even if it's less efficient
  /// so we can save the loads/stores of the leftover.
  if (DAG.getMachineFunction().getFunction().hasMinSize())
    return emitRepmovsB(Subtarget, DAG, dl, Chain, Dst, Src, Size);

  /// TODO: Revisit next line: big copy with ERMSB on march >= haswell are very
  /// efficient.
  if (!AlwaysInline && Size > Subtarget.getMaxInlineSizeThreshold())
    return SDValue();

  /// If we have enhanced repmovs we use it.
  if (Subtarget.hasERMSB())
    return emitRepmovsB(Subtarget, DAG, dl, Chain, Dst, Src, Size);

  assert(!Subtarget.hasERMSB() && "No efficient RepMovs");
  /// We assume runtime memcpy will do a better job for unaligned copies when
  /// ERMS is not present.
  if (!AlwaysInline && (Alignment < Align(4)))
    return SDValue();

  const MVT BlockType = getOptimalRepType(Subtarget, Alignment);
  const uint64_t BlockBytes = BlockType.getSizeInBits() / 8;
  const uint64_t BlockCount = Size / BlockBytes;
  const uint64_t BytesLeft = Size % BlockBytes;
  SDValue RepMovs =
      emitRepmovs(Subtarget, DAG, dl, Chain, Dst, Src,
                  DAG.getIntPtrConstant(BlockCount, dl), BlockType);

  /// RepMov can process the whole length.
  if (BytesLeft == 0)
    return RepMovs;

  assert(BytesLeft && "We have leftover at this point");

  // Handle the last 1 - 7 bytes.
  SmallVector<SDValue, 4> Results;
  Results.push_back(RepMovs);
  unsigned Offset = Size - BytesLeft;
  EVT DstVT = Dst.getValueType();
  EVT SrcVT = Src.getValueType();
  Results.push_back(DAG.getMemcpy(
      Chain, dl,
      DAG.getNode(ISD::ADD, dl, DstVT, Dst, DAG.getConstant(Offset, dl, DstVT)),
      DAG.getNode(ISD::ADD, dl, SrcVT, Src, DAG.getConstant(Offset, dl, SrcVT)),
      DAG.getConstant(BytesLeft, dl, SizeVT), Alignment, Alignment, isVolatile,
      /*AlwaysInline*/ true, /*CI=*/nullptr, std::nullopt,
      DstPtrInfo.getWithOffset(Offset), SrcPtrInfo.getWithOffset(Offset)));
  return DAG.getNode(ISD::TokenFactor, dl, MVT::Other, Results);
}

SDValue X86SelectionDAGInfo::EmitTargetCodeForMemcpy(
    SelectionDAG &DAG, const SDLoc &dl, SDValue Chain, SDValue Dst, SDValue Src,
    SDValue Size, Align DstAlign, Align SrcAlign, bool isVolatile,
    bool AlwaysInline, bool &IsTailCall, MachinePointerInfo DstPtrInfo,
    MachinePointerInfo SrcPtrInfo) const {
  IsTailCall = false;
  const X86Subtarget &Subtarget =
      DAG.getMachineFunction().getSubtarget<X86Subtarget>();
  if (Subtarget.isIA16()) {
    ConstantSDNode *ConstantSize = dyn_cast<ConstantSDNode>(Size);
    if (!ConstantSize)
      return SDValue();
    const MCPhysReg ClobberSet[] = {X86::CX, X86::DI, X86::SI};
    if (Subtarget.isRegisterReservedByUser(X86::CX) ||
        Subtarget.isRegisterReservedByUser(X86::DI) ||
        Subtarget.isRegisterReservedByUser(X86::SI) ||
        isBaseRegConflictPossible(DAG, ClobberSet))
      return SDValue();
    return emitIA16ConstantSizeRepmov(
        DAG, Subtarget, dl, Chain, Dst, Src, ConstantSize->getZExtValue(),
        Size.getValueType(), DstAlign, SrcAlign, isVolatile, DstPtrInfo,
        SrcPtrInfo);
  }

  // REP lowering below uses ECX/EDI (and ESI for memcpy), with only
  // address-size 32/64 instruction patterns. In IA-16 even the count and
  // near pointers are i16: copying them to those registers is invalid.
  // Let SelectionDAG expand into legal stores or the target's libcalls.
  if (Subtarget.is16Bit())
    return SDValue();

  // If to a segment-relative address space, use the default lowering.
  if (DstPtrInfo.getAddrSpace() >= 256 || SrcPtrInfo.getAddrSpace() >= 256)
    return SDValue();

  // REP MOVS uses EDI/ESI on x86-32. fall back only when EDI is
  // reserved so the generic expander can avoid emitting REP MOVS.
  if (!Subtarget.is64Bit() && Subtarget.isRegisterReservedByUser(X86::EDI))
    return SDValue();

  // If the base registers conflict with our physical registers, use the default
  // lowering.
  const MCPhysReg ClobberSet[] = {X86::RCX, X86::RSI, X86::RDI,
                                  X86::ECX, X86::ESI, X86::EDI};
  if (isBaseRegConflictPossible(DAG, ClobberSet))
    return SDValue();

  // If enabled and available, use fast short rep mov.
  if (Subtarget.getCLOpts().use_fsrm_for_memcpy && Subtarget.hasFSRM())
    return emitRepmovs(Subtarget, DAG, dl, Chain, Dst, Src, Size, MVT::i8);

  // Handle constant sizes
  if (ConstantSDNode *ConstantSize = dyn_cast<ConstantSDNode>(Size)) {
    Align Alignment = std::min(DstAlign, SrcAlign);
    return emitConstantSizeRepmov(DAG, Subtarget, dl, Chain, Dst, Src,
                                  ConstantSize->getZExtValue(),
                                  Size.getValueType(), Alignment, isVolatile,
                                  AlwaysInline, DstPtrInfo, SrcPtrInfo);
  }

  return SDValue();
}
