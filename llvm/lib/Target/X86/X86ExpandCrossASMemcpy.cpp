//===- X86ExpandCrossASMemcpy.cpp - Lower IA-16 segmented pointers -------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Canonicalize normalized huge-pointer operations and expand memory intrinsics
// that use IA-16 segmented pointers before SelectionDAG type legalization.
// Variable-sized memory intrinsics cannot use the normal libcalls because a
// 16-bit call ABI cannot carry a packed 32-bit segment:offset pointer. AS0 is
// itself segmented in compact/large models, while the far-memory SelectionDAG
// lowering is keyed to the explicit AS3 representation.
//
// Huge pointers retain a packed 16:16 ABI representation but use a canonical
// 20-bit linear semantic value:
//
//   linear  = ((segment << 4) + offset) & 0xfffff
//   segment = linear >> 4
//   offset  = linear & 0xf
//
//===----------------------------------------------------------------------===//

#include "X86.h"
#include "llvm/ADT/APInt.h"
#include "llvm/ADT/MapVector.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/IR/Constants.h"
#include "llvm/IR/DataLayout.h"
#include "llvm/IR/DiagnosticInfo.h"
#include "llvm/IR/Function.h"
#include "llvm/IR/IRBuilder.h"
#include "llvm/IR/Instructions.h"
#include "llvm/IR/IntrinsicInst.h"
#include "llvm/IR/Operator.h"
#include "llvm/Pass.h"
#include "llvm/Support/ErrorHandling.h"
#include "llvm/TargetParser/Triple.h"
#include <algorithm>

using namespace llvm;

namespace {

enum IA16AddressSpace : unsigned {
  DefaultDataAS = 0,
  DefaultCodeAS = 1,
  NearDataAS = 2,
  FarDataAS = 3,
  HugeDataAS = 4,
  NearCodeAS = 5,
  FarCodeAS = 6,
  CSDataAS = 7,
};

// Validate before AtomicExpand can replace an unsupported access with a
// libcall or another operation. Recover like AtomicExpand's handleFailure:
// retain the error diagnostic but remove the invalid instruction so later
// code generation cannot crash while processing already-rejected input.
class X86ValidateSegmentedAtomics : public FunctionPass {
public:
  static char ID;
  X86ValidateSegmentedAtomics() : FunctionPass(ID) {}

  bool runOnFunction(Function &F) override {
    if (F.getParent()->getTargetTriple().getArch() != Triple::ia16)
      return false;

    const DataLayout &DL = F.getParent()->getDataLayout();
    SmallVector<Instruction *, 4> Unsupported;
    for (BasicBlock &BB : F) {
      for (Instruction &I : BB) {
        Value *Ptr = nullptr;
        if (auto *LI = dyn_cast<LoadInst>(&I)) {
          if (LI->isAtomic())
            Ptr = LI->getPointerOperand();
        } else if (auto *SI = dyn_cast<StoreInst>(&I)) {
          if (SI->isAtomic())
            Ptr = SI->getPointerOperand();
        } else if (auto *RMW = dyn_cast<AtomicRMWInst>(&I)) {
          Ptr = RMW->getPointerOperand();
        } else if (auto *CX = dyn_cast<AtomicCmpXchgInst>(&I)) {
          Ptr = CX->getPointerOperand();
        }
        if (!Ptr)
          continue;
        unsigned AS = Ptr->getType()->getPointerAddressSpace();
        if (AS != HugeDataAS && AS != FarDataAS && AS != CSDataAS &&
            !(AS == DefaultDataAS && DL.getPointerSizeInBits(AS) == 32))
          continue;
        F.getContext().diagnose(DiagnosticInfoUnsupported(
            F, AS == HugeDataAS
                   ? "atomic access through an IA-16 huge pointer is not supported"
                   : "atomic access through an IA-16 segmented data pointer is not supported",
            DiagnosticLocation(I.getDebugLoc())));
        Unsupported.push_back(&I);
      }
    }
    for (Instruction *I : Unsupported) {
      if (!I->getType()->isVoidTy())
        I->replaceAllUsesWith(PoisonValue::get(I->getType()));
      I->eraseFromParent();
    }
    return !Unsupported.empty();
  }
};

class X86ExpandSegmentedMemory : public FunctionPass {
public:
  static char ID;
  X86ExpandSegmentedMemory() : FunctionPass(ID) {}

  bool runOnFunction(Function &F) override {
    if (F.getParent()->getTargetTriple().getArch() != Triple::ia16)
      return false;

    const DataLayout &DL = F.getParent()->getDataLayout();
    bool Changed = normalizeFixedFarPointerGEPs(F, DL);
    Changed |= normalizeHugePointerOperations(F, DL);
    Changed |= restoreStackMemsetAddressSpace(F, DL);

    SmallVector<MemIntrinsic *, 4> ToExpand;
    for (BasicBlock &BB : F)
      for (Instruction &I : BB)
        if (auto *MI = dyn_cast<MemIntrinsic>(&I))
          if (shouldExpand(*MI, DL))
            ToExpand.push_back(MI);

    for (MemIntrinsic *MI : ToExpand) {
      if (auto *MTI = dyn_cast<MemTransferInst>(MI))
        expandMemTransfer(MTI);
      else
        expandMemSet(cast<MemSetInst>(MI));
    }
    Changed |= !ToExpand.empty();

    // In compact/large models AS0 is a packed far pointer. Convert direct AS0
    // accesses to explicit AS3 so the existing far-memory lowering handles
    // them uniformly.
    Changed |= canonicalizeDefaultFarAccesses(F, DL);
    return Changed;
  }

private:
  static bool isDataAddressSpace(unsigned AS) {
    return AS == DefaultDataAS || AS == NearDataAS || AS == FarDataAS ||
           AS == HugeDataAS || AS == CSDataAS;
  }

  static bool isHugePointerType(Type *Ty) {
    auto *PT = dyn_cast<PointerType>(Ty);
    return PT && PT->getAddressSpace() == HugeDataAS;
  }

  static bool isSegmentedDataAddressSpace(const DataLayout &DL, unsigned AS) {
    return isDataAddressSpace(AS) && DL.getPointerSizeInBits(AS) == 32;
  }

  // Clang may cast an alloca pointer to the generic address space before
  // building a memory intrinsic. On IA-16 that cast drops the stack's
  // implicit SS segment, so a large memset can become a near DS libcall.
  // Recover only a direct cast/GEP chain rooted in an alloca in the stack
  // address space. In particular, a generic pointer argument is never
  // assumed to refer to SS.
  static const AllocaInst *getStackAlloca(Value *Ptr, unsigned StackAS) {
    while (Ptr) {
      if (auto *AI = dyn_cast<AllocaInst>(Ptr))
        return AI->getAddressSpace() == StackAS ? AI : nullptr;
      if (auto *GEP = dyn_cast<GEPOperator>(Ptr)) {
        Ptr = GEP->getPointerOperand();
        continue;
      }
      if (auto *Cast = dyn_cast<AddrSpaceCastOperator>(Ptr)) {
        unsigned SrcAS = Cast->getSrcAddressSpace();
        unsigned DstAS = Cast->getDestAddressSpace();
        if ((SrcAS != StackAS && SrcAS != DefaultDataAS) ||
            (DstAS != StackAS && DstAS != DefaultDataAS))
          return nullptr;
        Ptr = Cast->getOperand(0);
        continue;
      }
      if (auto *Cast = dyn_cast<BitCastOperator>(Ptr)) {
        Ptr = Cast->getOperand(0);
        continue;
      }
      return nullptr;
    }
    return nullptr;
  }

  static bool restoreStackMemsetAddressSpace(Function &F,
                                             const DataLayout &DL) {
    const unsigned StackAS = DL.getAllocaAddrSpace();
    // Retyping through the generic address space is only reversible when the
    // pointer representations have the same width. This covers tiny/small
    // near-data models while leaving far-default models to their own lowering.
    if (StackAS == DefaultDataAS ||
        DL.getPointerSizeInBits(StackAS) !=
            DL.getPointerSizeInBits(DefaultDataAS))
      return false;

    SmallVector<MemSetInst *, 4> ToRetype;
    for (BasicBlock &BB : F)
      for (Instruction &I : BB)
        if (auto *MSI = dyn_cast<MemSetInst>(&I))
          if (MSI->getDestAddressSpace() == DefaultDataAS &&
              getStackAlloca(MSI->getRawDest(), StackAS))
            ToRetype.push_back(MSI);

    for (MemSetInst *MSI : ToRetype) {
      IRBuilder<> Builder(MSI);
      Builder.SetCurrentDebugLocation(MSI->getDebugLoc());
      Value *StackDst = Builder.CreateAddrSpaceCast(
          MSI->getRawDest(), Builder.getPtrTy(StackAS),
          "ia16.stack.memset.dst");
      CallInst *StackMemset = Builder.CreateMemSet(
          StackDst, MSI->getValue(), MSI->getLength(), MSI->getDestAlign(),
          MSI->isVolatile(), MSI->getAAMetadata());
      StackMemset->setAttributes(MSI->getAttributes());
      StackMemset->copyMetadata(*MSI);
      StackMemset->setDebugLoc(MSI->getDebugLoc());
      MSI->eraseFromParent();
    }
    return !ToRetype.empty();
  }

  static void diagnoseUnsupported(Function &F, const Instruction &I,
                                  const Twine &Message) {
    F.getContext().diagnose(DiagnosticInfoUnsupported(
        F, Message, DiagnosticLocation(I.getDebugLoc())));
  }

  static Value *linearizePackedAddress(IRBuilder<> &Builder, Value *Packed,
                                       const Twine &Name,
                                       unsigned Mask = 0xfffff) {
    Packed = Builder.CreateZExtOrTrunc(Packed, Builder.getInt32Ty(),
                                       Name + ".packed32");
    Value *Segment = Builder.CreateLShr(Packed, 16, Name + ".segment");
    Value *Offset = Builder.CreateAnd(Packed, 0xffff, Name + ".offset");
    Value *Linear = Builder.CreateAdd(Builder.CreateShl(Segment, 4), Offset,
                                      Name + ".linear.unmasked");
    return Builder.CreateAnd(Linear, Mask, Name + ".linear");
  }

  static Value *linearizeHugePointer(IRBuilder<> &Builder, Value *Ptr,
                                     const Twine &Name) {
    Value *Packed =
        Builder.CreatePtrToInt(Ptr, Builder.getInt32Ty(), Name + ".packed");
    return linearizePackedAddress(Builder, Packed, Name);
  }

  static Value *canonicalHugePointer(IRBuilder<> &Builder, Value *Linear,
                                     const Twine &Name) {
    Linear = Builder.CreateZExtOrTrunc(Linear, Builder.getInt32Ty(),
                                       Name + ".linear32");
    Linear = Builder.CreateAnd(Linear, 0xfffff, Name + ".linear");
    Value *Segment = Builder.CreateLShr(Linear, 4, Name + ".segment");
    Value *Offset = Builder.CreateAnd(Linear, 0xf, Name + ".offset");
    Value *Packed = Builder.CreateOr(Builder.CreateShl(Segment, 16), Offset,
                                     Name + ".packed");
    return Builder.CreateIntToPtr(Packed, Builder.getPtrTy(HugeDataAS),
                                  Name + ".ptr");
  }

  static Value *hugePointerForAccess(IRBuilder<> &Builder, Value *Ptr,
                                     const Twine &Name) {
    // Preserve the physical address represented by the original pointer. GEP,
    // casts and ABI boundaries are normalized separately; a raw load from a
    // foreign object is still safe even when its spelling is non-canonical.
    Value *Packed =
        Builder.CreatePtrToInt(Ptr, Builder.getInt32Ty(), Name + ".packed");
    return Builder.CreateIntToPtr(Packed, Builder.getPtrTy(FarDataAS),
                                  Name + ".far");
  }

  static Value *computeGEPOffset(IRBuilder<> &Builder, GetElementPtrInst &GEP,
                                 const DataLayout &DL) {
    constexpr unsigned BitWidth = 32;
    SmallMapVector<Value *, APInt, 4> VariableOffsets;
    APInt ConstantOffset(BitWidth, 0);
    if (!GEP.collectOffset(DL, BitWidth, VariableOffsets, ConstantOffset))
      return nullptr;

    Value *Offset = ConstantInt::get(Builder.getInt32Ty(), ConstantOffset);
    for (const auto &[Index, Scale] : VariableOffsets) {
      Value *Index32 = Builder.CreateSExtOrTrunc(
          Index, Builder.getInt32Ty(), "huge.gep.index");
      Value *Scaled = Builder.CreateMul(
          Index32, ConstantInt::get(Builder.getInt32Ty(), Scale),
          "huge.gep.scaled");
      Offset = Builder.CreateAdd(Offset, Scaled, "huge.gep.offset");
    }
    return Offset;
  }

  static bool normalizeFixedFarPointerGEPs(Function &F,
                                           const DataLayout &DL) {
    SmallVector<GetElementPtrInst *, 16> GEPs;
    for (BasicBlock &BB : F)
      for (Instruction &I : BB)
        if (auto *GEP = dyn_cast<GetElementPtrInst>(&I)) {
          Type *Ty = GEP->getType();
          if (!Ty->isPointerTy())
            continue;
          unsigned AS = GEP->getPointerAddressSpace();
          if ((AS != DefaultDataAS && AS != FarDataAS) ||
              DL.getPointerSizeInBits(AS) != 32 ||
              DL.getIndexSizeInBits(AS) != 16)
            continue;
          GEPs.push_back(GEP);
        }

    bool Changed = false;
    for (GetElementPtrInst *GEP : GEPs) {
      constexpr unsigned OffsetWidth = 16;
      IntegerType *OffsetTy = IntegerType::get(F.getContext(), OffsetWidth);
      SmallMapVector<Value *, APInt, 4> VariableOffsets;
      APInt ConstantOffset(OffsetWidth, 0);
      if (!GEP->collectOffset(DL, OffsetWidth, VariableOffsets,
                              ConstantOffset))
        continue;
      if (ConstantOffset.isZero() && VariableOffsets.empty())
        continue;

      IRBuilder<> Builder(GEP);
      Builder.SetCurrentDebugLocation(GEP->getDebugLoc());
      Value *Offset = ConstantInt::get(OffsetTy, ConstantOffset);
      for (const auto &[Index, Scale] : VariableOffsets) {
        Value *Index16 = Builder.CreateSExtOrTrunc(
            Index, OffsetTy, "far.gep.index16");
        Value *Scaled = Builder.CreateMul(
            Index16, ConstantInt::get(OffsetTy, Scale), "far.gep.scaled");
        Offset = Builder.CreateAdd(Offset, Scaled, "far.gep.offset");
      }

      // AS3 and 32-bit default-data pointers in compact/large models use a
      // fixed segment with a wrapping 16-bit offset. Keep that distinction
      // explicit in IR so later far-memory lowering never mistakes an
      // arbitrary packed integer add for a typed pointer GEP.
      Value *PackedBase = Builder.CreatePtrToInt(
          GEP->getPointerOperand(), Builder.getInt32Ty(), "far.gep.base");
      Value *BaseSegment = Builder.CreateAnd(PackedBase, 0xffff0000,
                                             "far.gep.segment");
      Value *BaseOffset = Builder.CreateTrunc(PackedBase, OffsetTy,
                                              "far.gep.base.offset");
      Value *ResultOffset = Builder.CreateAdd(BaseOffset, Offset,
                                              "far.gep.result.offset");
      Value *PackedResult = Builder.CreateOr(
          BaseSegment, Builder.CreateZExt(ResultOffset, Builder.getInt32Ty()),
          "far.gep.packed");
      Value *Result = Builder.CreateIntToPtr(PackedResult, GEP->getType(),
                                             "far.gep.ptr");
      GEP->replaceAllUsesWith(Result);
      GEP->eraseFromParent();
      Changed = true;
    }
    return Changed;
  }

  static Value *packedDataPointer(IRBuilder<> &Builder, Value *Ptr,
                                  const DataLayout &DL,
                                  const Twine &Name) {
    unsigned AS = cast<PointerType>(Ptr->getType())->getAddressSpace();
    if (!isDataAddressSpace(AS))
      return nullptr;

    unsigned Bits = DL.getPointerSizeInBits(AS);
    if (Bits == 16) {
      Value *Far = Builder.CreateAddrSpaceCast(
          Ptr, Builder.getPtrTy(FarDataAS), Name + ".far");
      return Builder.CreatePtrToInt(Far, Builder.getInt32Ty(),
                                    Name + ".packed");
    }
    if (Bits == 32)
      return Builder.CreatePtrToInt(Ptr, Builder.getInt32Ty(),
                                    Name + ".packed");
    return nullptr;
  }

  static bool normalizeHugePointerOperations(Function &F,
                                             const DataLayout &DL) {
    SmallVector<Instruction *, 64> Worklist;
    for (BasicBlock &BB : F)
      for (Instruction &I : BB)
        Worklist.push_back(&I);

    bool Changed = false;
    for (Instruction *I : Worklist) {
      IRBuilder<> Builder(I);
      Builder.SetCurrentDebugLocation(I->getDebugLoc());

      if (auto *GEP = dyn_cast<GetElementPtrInst>(I)) {
        if (GEP->getPointerAddressSpace() != HugeDataAS)
          continue;
        Value *Offset = computeGEPOffset(Builder, *GEP, DL);
        if (!Offset) {
          diagnoseUnsupported(F, *GEP,
                              "unsupported scalable huge-pointer GEP");
          continue;
        }
        Value *Base = linearizeHugePointer(Builder, GEP->getPointerOperand(),
                                           "huge.gep.base");
        Value *Linear = Builder.CreateAdd(Base, Offset, "huge.gep.linear");
        Value *Result = canonicalHugePointer(Builder, Linear, "huge.gep");
        GEP->replaceAllUsesWith(Result);
        GEP->eraseFromParent();
        Changed = true;
        continue;
      }

      if (auto *PTI = dyn_cast<PtrToIntInst>(I)) {
        if (PTI->getPointerAddressSpace() != HugeDataAS)
          continue;
        Value *Linear = linearizeHugePointer(Builder, PTI->getPointerOperand(),
                                             "huge.ptrtoint");
        Value *Result = Builder.CreateZExtOrTrunc(
            Linear, PTI->getType(), "huge.ptrtoint.result");
        PTI->replaceAllUsesWith(Result);
        PTI->eraseFromParent();
        Changed = true;
        continue;
      }

      if (auto *ITP = dyn_cast<IntToPtrInst>(I)) {
        if (!isHugePointerType(ITP->getType()))
          continue;
        Value *Result = canonicalHugePointer(Builder, ITP->getOperand(0),
                                             "huge.inttoptr");
        ITP->replaceAllUsesWith(Result);
        ITP->eraseFromParent();
        Changed = true;
        continue;
      }

      if (auto *ASC = dyn_cast<AddrSpaceCastInst>(I)) {
        unsigned SrcAS = ASC->getSrcAddressSpace();
        unsigned DstAS = ASC->getDestAddressSpace();
        if (SrcAS != HugeDataAS && DstAS != HugeDataAS)
          continue;

        Value *Result = nullptr;
        if (DstAS == HugeDataAS) {
          Value *Packed = packedDataPointer(Builder, ASC->getOperand(0), DL,
                                            "huge.cast.source");
          if (Packed)
            Result = canonicalHugePointer(
                Builder, linearizePackedAddress(Builder, Packed,
                                                "huge.cast.source"),
                "huge.cast");
        } else if (isDataAddressSpace(DstAS)) {
          Value *Packed = Builder.CreatePtrToInt(
              ASC->getOperand(0), Builder.getInt32Ty(), "huge.cast.packed");
          if (DstAS == CSDataAS) {
            // A huge-to-CS LLVM addrspacecast preserves the addressed byte.
            // Keep the selector so target lowering can adjust the offset
            // relative to CS instead of merely discarding the high word.
            Value *Far = Builder.CreateIntToPtr(
                Packed, Builder.getPtrTy(FarDataAS), "huge.cast.far");
            Result = Builder.CreateAddrSpaceCast(Far, ASC->getType(),
                                                 "huge.cast.cs");
          } else {
            unsigned DstBits = DL.getPointerSizeInBits(DstAS);
            if (DstBits == 16)
              Packed = Builder.CreateTrunc(Packed, Builder.getInt16Ty(),
                                           "huge.cast.offset");
            else if (DstBits != 32)
              Packed = nullptr;
            if (Packed)
              Result = Builder.CreateIntToPtr(Packed, ASC->getType(),
                                              "huge.cast.result");
          }
        }

        if (!Result) {
          diagnoseUnsupported(F, *ASC,
                              "unsupported IA-16 huge-pointer address-space cast");
          continue;
        }
        ASC->replaceAllUsesWith(Result);
        ASC->eraseFromParent();
        Changed = true;
        continue;
      }

      if (auto *Cmp = dyn_cast<ICmpInst>(I)) {
        if (!isHugePointerType(Cmp->getOperand(0)->getType()))
          continue;
        Value *LHS = linearizeHugePointer(Builder, Cmp->getOperand(0),
                                          "huge.cmp.lhs");
        Value *RHS = linearizeHugePointer(Builder, Cmp->getOperand(1),
                                          "huge.cmp.rhs");
        Value *Result = Builder.CreateICmp(Cmp->getPredicate(), LHS, RHS,
                                           "huge.cmp");
        Cmp->replaceAllUsesWith(Result);
        Cmp->eraseFromParent();
        Changed = true;
        continue;
      }

      if (auto *LI = dyn_cast<LoadInst>(I)) {
        if (LI->getPointerAddressSpace() != HugeDataAS)
          continue;
        if (LI->isAtomic()) {
          diagnoseUnsupported(F, *LI,
                              "atomic access through an IA-16 huge pointer is not supported");
          continue;
        }
        // Keep the load in AS4 so SelectionDAG can retain huge-pointer carry
        // when it splits a wide access. The far-memory lowering accepts the
        // packed 16:16 representation directly.
        continue;
      }

      if (auto *SI = dyn_cast<StoreInst>(I)) {
        if (isHugePointerType(SI->getValueOperand()->getType())) {
          Value *Linear = linearizeHugePointer(
              Builder, SI->getValueOperand(), "huge.store.value");
          SI->setOperand(0,
                         canonicalHugePointer(Builder, Linear,
                                              "huge.store.value"));
          Changed = true;
        }
        if (SI->getPointerAddressSpace() == HugeDataAS) {
          if (SI->isAtomic()) {
            diagnoseUnsupported(F, *SI,
                                "atomic access through an IA-16 huge pointer is not supported");
            continue;
          }
          // Keep the store in AS4; SelectionDAG must see that its address
          // arithmetic is linear and can carry into the segment component.
        }
        continue;
      }

      if (auto *RMW = dyn_cast<AtomicRMWInst>(I)) {
        if (RMW->getPointerAddressSpace() == HugeDataAS)
          diagnoseUnsupported(F, *RMW,
                              "atomic access through an IA-16 huge pointer is not supported");
        continue;
      }
      if (auto *CX = dyn_cast<AtomicCmpXchgInst>(I)) {
        if (CX->getPointerAddressSpace() == HugeDataAS)
          diagnoseUnsupported(F, *CX,
                              "atomic access through an IA-16 huge pointer is not supported");
        continue;
      }

      if (auto *CB = dyn_cast<CallBase>(I)) {
        // This operand identifies the TLS allocation; it is not an ordinary
        // pointer argument. The intrinsic requires a GlobalValue until TLS
        // lowering resolves its per-thread address.
        if (CB->getIntrinsicID() == Intrinsic::threadlocal_address)
          continue;
        for (unsigned N = 0, E = CB->arg_size(); N != E; ++N) {
          Value *Arg = CB->getArgOperand(N);
          if (!isHugePointerType(Arg->getType()))
            continue;
          Value *Linear =
              linearizeHugePointer(Builder, Arg, "huge.call.argument");
          CB->setArgOperand(
              N, canonicalHugePointer(Builder, Linear,
                                      "huge.call.argument"));
          Changed = true;
        }
        continue;
      }

      if (auto *RI = dyn_cast<ReturnInst>(I)) {
        Value *Ret = RI->getReturnValue();
        if (!Ret || !isHugePointerType(Ret->getType()))
          continue;
        Value *Linear =
            linearizeHugePointer(Builder, Ret, "huge.return.value");
        RI->setOperand(
            0, canonicalHugePointer(Builder, Linear, "huge.return.value"));
        Changed = true;
      }
    }
    return Changed;
  }

  static bool shouldExpand(const MemIntrinsic &MI, const DataLayout &DL) {
    if (const auto *MTI = dyn_cast<MemTransferInst>(&MI)) {
      unsigned SrcAS = MTI->getSourceAddressSpace();
      unsigned DstAS = MTI->getDestAddressSpace();
      return isDataAddressSpace(SrcAS) && isDataAddressSpace(DstAS) &&
             (SrcAS == CSDataAS || DstAS == CSDataAS ||
              isSegmentedDataAddressSpace(DL, SrcAS) ||
              isSegmentedDataAddressSpace(DL, DstAS));
    }

    const auto &MSI = cast<MemSetInst>(MI);
    const unsigned StackAS = DL.getAllocaAddrSpace();
    // Constant small near-stack fills can use legal word stores or the
    // native 16-bit REP lowering. Keep dynamic/segmented operations here,
    // where their lengths and pointer representations are handled explicitly.
    if (MSI.getDestAddressSpace() == StackAS &&
        DL.getPointerSizeInBits(StackAS) == 16 && !MSI.isVolatile())
      if (const auto *Size = dyn_cast<ConstantInt>(MSI.getLength()))
        if (Size->getValue().ule(32) ||
            (MI.getFunction()->hasMinSize() && Size->getValue().ule(65535)))
          return false;
    return (StackAS != DefaultDataAS &&
            MSI.getDestAddressSpace() == StackAS) ||
           MSI.getDestAddressSpace() == CSDataAS ||
           isSegmentedDataAddressSpace(DL, MSI.getDestAddressSpace());
  }

  static Value *getPackedFarAddress(IRBuilder<> &Builder, Value *Ptr,
                                    const DataLayout &DL) {
    Value *Packed = packedDataPointer(Builder, Ptr, DL, "memmove.address");
    if (!Packed)
      report_fatal_error("unexpected IA-16 pointer in memory operation");
    return Packed;
  }

  static Value *buildCopyBackward(IRBuilder<> &Builder, Value *Dst, Value *Src,
                                  Value *Len, const DataLayout &DL) {
    bool HasCSData = Dst->getType()->getPointerAddressSpace() == CSDataAS ||
                     Src->getType()->getPointerAddressSpace() == CSDataAS;
    unsigned AddressMask = HasCSData ? 0x1fffff : 0xfffff;
    Value *DstLinear = linearizePackedAddress(
        Builder, getPackedFarAddress(Builder, Dst, DL), "memmove.dst", AddressMask);
    Value *SrcLinear = linearizePackedAddress(
        Builder, getPackedFarAddress(Builder, Src, DL), "memmove.src", AddressMask);

    // CS data can reside in the HMA with A20 enabled. Preserve bit 20 when
    // comparing its physical address; the existing huge-pointer convention
    // retains its historical 20-bit wrap for other transfers.
    Value *Distance = Builder.CreateAnd(
        Builder.CreateSub(DstLinear, SrcLinear, "memmove.distance.unmasked"),
        AddressMask, "memmove.distance");
    Value *NonZeroDistance = Builder.CreateICmpNE(
        Distance, Builder.getInt32(0), "memmove.dst.differs");

    auto *LenTy = cast<IntegerType>(Len->getType());
    unsigned CompareBits = std::max(32u, LenTy->getBitWidth());
    Type *CompareTy = IntegerType::get(Builder.getContext(), CompareBits);
    Value *DistanceWide = Builder.CreateZExtOrTrunc(Distance, CompareTy);
    Value *LenWide = Builder.CreateZExtOrTrunc(Len, CompareTy);
    Value *RangesOverlap =
        Builder.CreateICmpULT(DistanceWide, LenWide, "memmove.overlap");
    return Builder.CreateAnd(NonZeroDistance, RangesOverlap,
                             "memmove.copy.backward");
  }

  static Value *offsetBytePointer(IRBuilder<> &Builder, Value *Ptr,
                                  Value *Idx, const Twine &Name) {
    unsigned AS = cast<PointerType>(Ptr->getType())->getAddressSpace();
    if (AS != HugeDataAS) {
      // Memory lengths and their induction variables are unsigned. GEP
      // otherwise sign-extends an i16 counter into a far pointer's i32 index,
      // changing its selector once the byte offset reaches 32768.
      const DataLayout &DL =
          Builder.GetInsertBlock()->getModule()->getDataLayout();
      Value *Index = Builder.CreateZExtOrTrunc(
          Idx, Builder.getIntNTy(DL.getIndexSizeInBits(AS)), Name + ".index");
      return Builder.CreateGEP(Builder.getInt8Ty(), Ptr, Index, Name);
    }

    Value *Linear = linearizeHugePointer(Builder, Ptr, Name);
    Value *Index = Builder.CreateZExtOrTrunc(Idx, Builder.getInt32Ty(),
                                             Name + ".index");
    Value *Advanced = Builder.CreateAnd(
        Builder.CreateAdd(Linear, Index, Name + ".advanced.unmasked"),
        0xfffff, Name + ".advanced");
    Value *Canonical = canonicalHugePointer(Builder, Advanced, Name);
    return hugePointerForAccess(Builder, Canonical, Name);
  }

  static void emitByteCopy(IRBuilder<> &Builder, Value *Dst, Value *Src,
                           Value *Idx, bool IsVolatile) {
    Value *SrcPtr =
        offsetBytePointer(Builder, Src, Idx, "memtransfer.src.byte");
    Value *DstPtr =
        offsetBytePointer(Builder, Dst, Idx, "memtransfer.dst.byte");
    LoadInst *Byte = Builder.CreateAlignedLoad(
        Builder.getInt8Ty(), SrcPtr, Align(1), IsVolatile, "memtransfer.byte");
    Builder.CreateAlignedStore(Byte, DstPtr, Align(1), IsVolatile);
  }

  static void emitByteSet(IRBuilder<> &Builder, Value *Dst, Value *Byte,
                          Value *Idx, bool IsVolatile) {
    Value *DstPtr = offsetBytePointer(Builder, Dst, Idx, "memset.dst.byte");
    Builder.CreateAlignedStore(Byte, DstPtr, Align(1), IsVolatile);
  }

  static void emitForwardTransferLoop(IRBuilder<> &Builder,
                                      BasicBlock *EntryBB, BasicBlock *LoopBB,
                                      BasicBlock *ExitBB, Value *Dst, Value *Src,
                                      Value *Len, bool IsVolatile) {
    Builder.SetInsertPoint(LoopBB);
    PHINode *Idx = Builder.CreatePHI(Len->getType(), 2, "memtransfer.idx");
    Idx->addIncoming(ConstantInt::get(Len->getType(), 0), EntryBB);
    emitByteCopy(Builder, Dst, Src, Idx, IsVolatile);
    Value *NextIdx = Builder.CreateAdd(
        Idx, ConstantInt::get(Len->getType(), 1), "memtransfer.next");
    Idx->addIncoming(NextIdx, LoopBB);
    Builder.CreateCondBr(Builder.CreateICmpEQ(NextIdx, Len), ExitBB, LoopBB);
  }

  static void emitBackwardTransferLoop(IRBuilder<> &Builder,
                                       BasicBlock *EntryBB, BasicBlock *LoopBB,
                                       BasicBlock *ExitBB, Value *Dst,
                                       Value *Src, Value *Len,
                                       bool IsVolatile) {
    Builder.SetInsertPoint(LoopBB);
    PHINode *Idx = Builder.CreatePHI(Len->getType(), 2, "memtransfer.idx");
    Idx->addIncoming(Len, EntryBB);
    Value *NextIdx = Builder.CreateSub(
        Idx, ConstantInt::get(Len->getType(), 1), "memtransfer.prev");
    emitByteCopy(Builder, Dst, Src, NextIdx, IsVolatile);
    Idx->addIncoming(NextIdx, LoopBB);
    Builder.CreateCondBr(
        Builder.CreateICmpEQ(NextIdx, ConstantInt::get(Len->getType(), 0)),
        ExitBB, LoopBB);
  }

  static void expandMemTransfer(MemTransferInst *MTI) {
    IRBuilder<> Builder(MTI);
    Builder.SetCurrentDebugLocation(MTI->getDebugLoc());
    Value *Dst = MTI->getRawDest();
    Value *Src = MTI->getRawSource();
    Value *Len = MTI->getLength();
    bool IsMove = isa<MemMoveInst>(MTI);

    Function *F = MTI->getFunction();
    const DataLayout &DL = F->getParent()->getDataLayout();
    BasicBlock *PreBB = MTI->getParent();
    BasicBlock *ExitBB = PreBB->splitBasicBlock(MTI, "memtransfer.done");
    BasicBlock *ForwardBB =
        BasicBlock::Create(F->getContext(), "memtransfer.forward", F, ExitBB);
    BasicBlock *DispatchBB = nullptr;
    BasicBlock *BackwardBB = nullptr;
    if (IsMove) {
      DispatchBB = BasicBlock::Create(F->getContext(), "memmove.dispatch", F,
                                      ForwardBB);
      BackwardBB = BasicBlock::Create(F->getContext(), "memtransfer.backward",
                                      F, ExitBB);
    }

    PreBB->getTerminator()->eraseFromParent();
    Builder.SetInsertPoint(PreBB);
    Value *IsZero = Builder.CreateICmpEQ(
        Len, ConstantInt::get(Len->getType(), 0), "memtransfer.empty");
    Builder.CreateCondBr(IsZero, ExitBB, IsMove ? DispatchBB : ForwardBB);

    BasicBlock *LoopEntryBB = PreBB;
    if (IsMove) {
      Builder.SetInsertPoint(DispatchBB);
      Builder.CreateCondBr(buildCopyBackward(Builder, Dst, Src, Len, DL),
                           BackwardBB, ForwardBB);
      LoopEntryBB = DispatchBB;
    }

    emitForwardTransferLoop(Builder, LoopEntryBB, ForwardBB, ExitBB, Dst, Src,
                            Len, MTI->isVolatile());
    if (IsMove)
      emitBackwardTransferLoop(Builder, DispatchBB, BackwardBB, ExitBB, Dst,
                               Src, Len, MTI->isVolatile());
    MTI->eraseFromParent();
  }

  static void expandMemSet(MemSetInst *MSI) {
    Value *Len = MSI->getLength();
    auto *LenCI = dyn_cast<ConstantInt>(Len);

    // A non-volatile zero-length memset has no memory effects.
    if (LenCI && LenCI->isZero() && !MSI->isVolatile()) {
      MSI->eraseFromParent();
      return;
    }

    IRBuilder<> Builder(MSI);
    Builder.SetCurrentDebugLocation(MSI->getDebugLoc());
    Value *Dst = MSI->getRawDest();
    Value *Byte = MSI->getValue();

    // A constant count that fits in a native word does not need an i64
    // induction variable merely because the frontend chose a wide overload.
    // This preserves the number/order of volatile byte accesses as well.
    if (LenCI && LenCI->getValue().ule(65535))
      Len = Builder.getInt16(LenCI->getZExtValue());

    Function *F = MSI->getFunction();
    BasicBlock *PreBB = MSI->getParent();
    BasicBlock *ExitBB = PreBB->splitBasicBlock(MSI, "memset.done");
    BasicBlock *LoopBB =
        BasicBlock::Create(F->getContext(), "memset.loop", F, ExitBB);
    PreBB->getTerminator()->eraseFromParent();
    Builder.SetInsertPoint(PreBB);
    if (LenCI && !LenCI->isZero())
      Builder.CreateBr(LoopBB);
    else
      Builder.CreateCondBr(
          Builder.CreateICmpEQ(Len, ConstantInt::get(Len->getType(), 0)),
          ExitBB, LoopBB);

    Builder.SetInsertPoint(LoopBB);
    PHINode *Idx = Builder.CreatePHI(Len->getType(), 2, "memset.idx");
    Idx->addIncoming(ConstantInt::get(Len->getType(), 0), PreBB);
    emitByteSet(Builder, Dst, Byte, Idx, MSI->isVolatile());
    Value *NextIdx = Builder.CreateAdd(
        Idx, ConstantInt::get(Len->getType(), 1), "memset.next");
    Idx->addIncoming(NextIdx, LoopBB);
    Builder.CreateCondBr(Builder.CreateICmpEQ(NextIdx, Len), ExitBB, LoopBB);
    MSI->eraseFromParent();
  }

  static bool canonicalizeDefaultFarAccesses(Function &F,
                                             const DataLayout &DL) {
    if (DL.getPointerSizeInBits(DefaultDataAS) != 32)
      return false;

    SmallVector<Instruction *, 16> Accesses;
    for (BasicBlock &BB : F) {
      for (Instruction &I : BB) {
        if (auto *LI = dyn_cast<LoadInst>(&I)) {
          if (LI->getPointerAddressSpace() != DefaultDataAS)
            continue;
          if (LI->isAtomic()) {
            diagnoseUnsupported(F, I,
                                "atomic access through an IA-16 segmented data pointer is not supported");
            continue;
          }
          Accesses.push_back(LI);
        } else if (auto *SI = dyn_cast<StoreInst>(&I)) {
          if (SI->getPointerAddressSpace() != DefaultDataAS)
            continue;
          if (SI->isAtomic()) {
            diagnoseUnsupported(F, I,
                                "atomic access through an IA-16 segmented data pointer is not supported");
            continue;
          }
          Accesses.push_back(SI);
        } else if (auto *RMW = dyn_cast<AtomicRMWInst>(&I)) {
          if (RMW->getPointerAddressSpace() == DefaultDataAS)
            diagnoseUnsupported(F, I,
                                "atomic access through an IA-16 segmented data pointer is not supported");
        } else if (auto *CX = dyn_cast<AtomicCmpXchgInst>(&I)) {
          if (CX->getPointerAddressSpace() == DefaultDataAS)
            diagnoseUnsupported(F, I,
                                "atomic access through an IA-16 segmented data pointer is not supported");
        }
      }
    }

    for (Instruction *I : Accesses) {
      Value *Ptr = isa<LoadInst>(I) ? cast<LoadInst>(I)->getPointerOperand()
                                    : cast<StoreInst>(I)->getPointerOperand();
      IRBuilder<> Builder(I);
      Builder.SetCurrentDebugLocation(I->getDebugLoc());
      Value *Packed = Builder.CreatePtrToInt(
          Ptr, Builder.getInt32Ty(), "ia16.default.far.packed");
      Value *FarPtr = Builder.CreateIntToPtr(
          Packed, Builder.getPtrTy(FarDataAS), "ia16.default.far.ptr");
      if (auto *LI = dyn_cast<LoadInst>(I))
        LI->setOperand(0, FarPtr);
      else
        cast<StoreInst>(I)->setOperand(1, FarPtr);
    }
    return !Accesses.empty();
  }
};

char X86ValidateSegmentedAtomics::ID = 0;
char X86ExpandSegmentedMemory::ID = 0;
} // namespace

FunctionPass *llvm::createX86ExpandCrossASMemcpyPass() {
  return new X86ExpandSegmentedMemory();
}

FunctionPass *llvm::createX86ValidateSegmentedAtomicsPass() {
  return new X86ValidateSegmentedAtomics();
}
