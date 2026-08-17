//===- X86ExpandCrossASMemcpy.cpp - Expand IA-16 memory operations -------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Canonicalize memory operations that use IA-16 segmented pointers before
// SelectionDAG type legalization. Variable-sized memory intrinsics cannot use
// the normal libcalls because a 16-bit call ABI cannot carry a packed 32-bit
// segment:offset pointer. In addition, AS0 itself is segmented in the compact
// and large memory models, while the backend's far-memory lowering is keyed to
// the explicit AS3 representation.
//
//===----------------------------------------------------------------------===//

#include "X86.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/IR/DataLayout.h"
#include "llvm/IR/Function.h"
#include "llvm/IR/IRBuilder.h"
#include "llvm/IR/Instructions.h"
#include "llvm/IR/IntrinsicInst.h"
#include "llvm/Pass.h"
#include "llvm/Support/ErrorHandling.h"
#include "llvm/TargetParser/Triple.h"
#include <algorithm>

using namespace llvm;

namespace {

// IA-16 target address spaces. AS0/AS1 are memory-model-dependent defaults;
// AS2/AS5 force near data/code; AS3/AS6 force far data/code; AS4 is normalized
// huge data.
enum IA16AddressSpace : unsigned {
  DefaultDataAS = 0,
  DefaultCodeAS = 1,
  NearDataAS = 2,
  FarDataAS = 3,
  HugeDataAS = 4,
  NearCodeAS = 5,
  FarCodeAS = 6,
};

class X86ExpandSegmentedMemory : public FunctionPass {
public:
  static char ID;
  X86ExpandSegmentedMemory() : FunctionPass(ID) {}

  bool runOnFunction(Function &F) override {
    if (F.getParent()->getTargetTriple().getArch() != Triple::ia16)
      return false;

    const DataLayout &DL = F.getParent()->getDataLayout();
    SmallVector<MemIntrinsic *, 4> ToExpand;

    for (BasicBlock &BB : F) {
      for (Instruction &I : BB) {
        auto *MI = dyn_cast<MemIntrinsic>(&I);
        if (MI && shouldExpand(*MI, DL))
          ToExpand.push_back(MI);
      }
    }

    for (MemIntrinsic *MI : ToExpand) {
      if (auto *MTI = dyn_cast<MemTransferInst>(MI))
        expandMemTransfer(MTI);
      else
        expandMemSet(cast<MemSetInst>(MI));
    }

    // In compact/large models AS0 is a packed far pointer. Canonicalize direct
    // AS0 loads/stores to explicit AS3 after expanding intrinsics, so the
    // existing far-memory SelectionDAG lowering handles both original and
    // newly-created accesses uniformly.
    bool Canonicalized = canonicalizeDefaultFarAccesses(F, DL);
    return !ToExpand.empty() || Canonicalized;
  }

private:
  static bool isDataAddressSpace(unsigned AS) {
    return AS == DefaultDataAS || AS == NearDataAS || AS == FarDataAS ||
           AS == HugeDataAS;
  }

  static bool isSegmentedDataAddressSpace(const DataLayout &DL, unsigned AS) {
    return isDataAddressSpace(AS) && DL.getPointerSizeInBits(AS) == 32;
  }

  static bool shouldExpand(const MemIntrinsic &MI, const DataLayout &DL) {
    if (const auto *MTI = dyn_cast<MemTransferInst>(&MI)) {
      unsigned SrcAS = MTI->getSourceAddressSpace();
      unsigned DstAS = MTI->getDestAddressSpace();
      return isDataAddressSpace(SrcAS) && isDataAddressSpace(DstAS) &&
             (isSegmentedDataAddressSpace(DL, SrcAS) ||
              isSegmentedDataAddressSpace(DL, DstAS));
    }

    const auto &MSI = cast<MemSetInst>(MI);
    unsigned DstAS = MSI.getDestAddressSpace();
    return isSegmentedDataAddressSpace(DL, DstAS);
  }

  static Value *getPackedFarAddress(IRBuilder<> &Builder, Value *Ptr,
                                    const DataLayout &DL) {
    auto *PtrTy = cast<PointerType>(Ptr->getType());
    unsigned PtrBits = DL.getPointerSizeInBits(PtrTy->getAddressSpace());

    if (PtrBits == 16) {
      // Canonicalize near data pointers through DS using the target's existing
      // near-data -> far-data addrspacecast lowering.
      Ptr = Builder.CreateAddrSpaceCast(Ptr, Builder.getPtrTy(FarDataAS),
                                        "memmove.far.ptr");
      PtrBits = 32;
    }

    if (PtrBits != 32)
      report_fatal_error("unexpected IA-16 pointer width in memory operation");
    return Builder.CreatePtrToInt(Ptr, Builder.getInt32Ty(),
                                  "memmove.packed.addr");
  }

  static Value *linearizePackedAddress(IRBuilder<> &Builder, Value *Packed,
                                       const Twine &Name) {
    Value *Segment = Builder.CreateLShr(Packed, 16, Name + ".segment");
    Value *Offset = Builder.CreateAnd(Packed, 0xffff, Name + ".offset");
    Value *Linear = Builder.CreateAdd(Builder.CreateShl(Segment, 4), Offset,
                                      Name + ".linear.unmasked");
    // Normalized huge pointers use the 20-bit real-mode address domain.
    return Builder.CreateAnd(Linear, 0xfffff, Name + ".linear");
  }

  static Value *buildCopyBackward(IRBuilder<> &Builder, Value *Dst, Value *Src,
                                  Value *Len, const DataLayout &DL) {
    Value *DstAddr = getPackedFarAddress(Builder, Dst, DL);
    Value *SrcAddr = getPackedFarAddress(Builder, Src, DL);
    Value *DstSeg = Builder.CreateLShr(DstAddr, 16, "memmove.dst.seg");
    Value *SrcSeg = Builder.CreateLShr(SrcAddr, 16, "memmove.src.seg");
    Value *DstOff = Builder.CreateAnd(DstAddr, 0xffff, "memmove.dst.off");
    Value *SrcOff = Builder.CreateAnd(SrcAddr, 0xffff, "memmove.src.off");

    unsigned DstAS = cast<PointerType>(Dst->getType())->getAddressSpace();
    unsigned SrcAS = cast<PointerType>(Src->getType())->getAddressSpace();
    bool HasHugePointer = DstAS == HugeDataAS || SrcAS == HugeDataAS;

    Value *SameAddressDomain;
    Value *DstPosition;
    Value *SrcPosition;
    if (HasHugePointer) {
      // Huge pointers are normalized and may cross segment boundaries, so use
      // their real-mode linear positions for overlap detection.
      SameAddressDomain = Builder.getTrue();
      DstPosition = linearizePackedAddress(Builder, DstAddr, "memmove.dst");
      SrcPosition = linearizePackedAddress(Builder, SrcAddr, "memmove.src");
    } else {
      // Far objects are confined to one segment. Different segments are
      // distinct language-level object domains even though real-mode physical
      // addresses can have non-normalized aliases.
      SameAddressDomain =
          Builder.CreateICmpEQ(DstSeg, SrcSeg, "memmove.same.segment");
      DstPosition = DstOff;
      SrcPosition = SrcOff;
    }

    Value *DstAfterSrc = Builder.CreateICmpUGT(
        DstPosition, SrcPosition, "memmove.dst.after.src");

    auto *LenTy = cast<IntegerType>(Len->getType());
    unsigned CompareBits = std::max(32u, LenTy->getBitWidth());
    Type *CompareTy = IntegerType::get(Builder.getContext(), CompareBits);
    Value *DstPositionWide =
        Builder.CreateZExtOrTrunc(DstPosition, CompareTy);
    Value *SrcPositionWide =
        Builder.CreateZExtOrTrunc(SrcPosition, CompareTy);
    Value *LenWide = Builder.CreateZExtOrTrunc(Len, CompareTy);
    Value *Distance = Builder.CreateSub(DstPositionWide, SrcPositionWide,
                                        "memmove.distance");
    Value *RangesOverlap =
        Builder.CreateICmpULT(Distance, LenWide, "memmove.overlap");

    return Builder.CreateAnd(
        SameAddressDomain, Builder.CreateAnd(DstAfterSrc, RangesOverlap),
        "memmove.copy.backward");
  }

  static Value *offsetBytePointer(IRBuilder<> &Builder, Value *Ptr,
                                  Value *Idx, const Twine &Name) {
    unsigned AS = cast<PointerType>(Ptr->getType())->getAddressSpace();
    if (AS != HugeDataAS)
      return Builder.CreateGEP(Builder.getInt8Ty(), Ptr, Idx, Name);

    // Keep every huge-pointer access normalized. Generic GEP arithmetic on the
    // packed representation would increment the offset field without carrying
    // into the segment field at a 64 KiB boundary.
    Value *Packed =
        Builder.CreatePtrToInt(Ptr, Builder.getInt32Ty(), Name + ".packed");
    Value *Linear = linearizePackedAddress(Builder, Packed, Name);
    Value *Index = Builder.CreateZExtOrTrunc(Idx, Builder.getInt32Ty(),
                                             Name + ".index");
    Linear = Builder.CreateAdd(Linear, Index, Name + ".advanced.unmasked");
    Linear = Builder.CreateAnd(Linear, 0xfffff, Name + ".advanced");
    Value *Segment = Builder.CreateLShr(Linear, 4, Name + ".new.segment");
    Value *Offset = Builder.CreateAnd(Linear, 0xf, Name + ".new.offset");
    Value *Normalized = Builder.CreateOr(
        Builder.CreateShl(Segment, 16), Offset, Name + ".normalized");
    return Builder.CreateIntToPtr(Normalized, Ptr->getType(), Name + ".ptr");
  }

  static void emitByteCopy(IRBuilder<> &Builder, Value *Dst, Value *Src,
                           Value *Idx, bool IsVolatile) {
    // Do not mark these GEPs inbounds: a raw memory intrinsic does not
    // establish the source-level object bounds required by that contract.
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

    Value *NextIdx =
        Builder.CreateAdd(Idx, ConstantInt::get(Len->getType(), 1),
                          "memtransfer.next");
    Idx->addIncoming(NextIdx, LoopBB);
    Value *Done = Builder.CreateICmpEQ(NextIdx, Len);
    Builder.CreateCondBr(Done, ExitBB, LoopBB);
  }

  static void emitBackwardTransferLoop(IRBuilder<> &Builder,
                                       BasicBlock *EntryBB, BasicBlock *LoopBB,
                                       BasicBlock *ExitBB, Value *Dst,
                                       Value *Src, Value *Len,
                                       bool IsVolatile) {
    Builder.SetInsertPoint(LoopBB);
    PHINode *Idx = Builder.CreatePHI(Len->getType(), 2, "memtransfer.idx");
    Idx->addIncoming(Len, EntryBB);

    Value *NextIdx =
        Builder.CreateSub(Idx, ConstantInt::get(Len->getType(), 1),
                          "memtransfer.prev");
    emitByteCopy(Builder, Dst, Src, NextIdx, IsVolatile);
    Idx->addIncoming(NextIdx, LoopBB);
    Value *Done = Builder.CreateICmpEQ(
        NextIdx, ConstantInt::get(Len->getType(), 0));
    Builder.CreateCondBr(Done, ExitBB, LoopBB);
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
      Value *CopyBackward = buildCopyBackward(Builder, Dst, Src, Len, DL);
      Builder.CreateCondBr(CopyBackward, BackwardBB, ForwardBB);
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
    IRBuilder<> Builder(MSI);
    Builder.SetCurrentDebugLocation(MSI->getDebugLoc());
    Value *Dst = MSI->getRawDest();
    Value *Byte = MSI->getValue();
    Value *Len = MSI->getLength();

    Function *F = MSI->getFunction();
    BasicBlock *PreBB = MSI->getParent();
    BasicBlock *ExitBB = PreBB->splitBasicBlock(MSI, "memset.done");
    BasicBlock *LoopBB =
        BasicBlock::Create(F->getContext(), "memset.loop", F, ExitBB);

    PreBB->getTerminator()->eraseFromParent();
    Builder.SetInsertPoint(PreBB);
    Value *IsZero = Builder.CreateICmpEQ(
        Len, ConstantInt::get(Len->getType(), 0), "memset.empty");
    Builder.CreateCondBr(IsZero, ExitBB, LoopBB);

    Builder.SetInsertPoint(LoopBB);
    PHINode *Idx = Builder.CreatePHI(Len->getType(), 2, "memset.idx");
    Idx->addIncoming(ConstantInt::get(Len->getType(), 0), PreBB);
    emitByteSet(Builder, Dst, Byte, Idx, MSI->isVolatile());
    Value *NextIdx = Builder.CreateAdd(
        Idx, ConstantInt::get(Len->getType(), 1), "memset.next");
    Idx->addIncoming(NextIdx, LoopBB);
    Value *Done = Builder.CreateICmpEQ(NextIdx, Len);
    Builder.CreateCondBr(Done, ExitBB, LoopBB);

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
          if (LI->getPointerAddressSpace() == DefaultDataAS)
            Accesses.push_back(LI);
        } else if (auto *SI = dyn_cast<StoreInst>(&I)) {
          if (SI->getPointerAddressSpace() == DefaultDataAS)
            Accesses.push_back(SI);
        }
      }
    }

    for (Instruction *I : Accesses) {
      Value *Ptr;
      if (auto *LI = dyn_cast<LoadInst>(I)) {
        if (LI->isAtomic())
          report_fatal_error(
              "atomic load through an IA-16 far data pointer is unsupported");
        Ptr = LI->getPointerOperand();
      } else {
        auto *SI = cast<StoreInst>(I);
        if (SI->isAtomic())
          report_fatal_error(
              "atomic store through an IA-16 far data pointer is unsupported");
        Ptr = SI->getPointerOperand();
      }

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

char X86ExpandSegmentedMemory::ID = 0;
} // namespace

FunctionPass *llvm::createX86ExpandCrossASMemcpyPass() {
  return new X86ExpandSegmentedMemory();
}
