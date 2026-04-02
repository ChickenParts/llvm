//===- X86ExpandCrossASMemcpy.cpp - Expand cross-AS memcpy for IA-16 -----===//
//
// Expand llvm.memcpy/memmove with cross-address-space pointers to byte loops.
// LLVM's SelectionDAG cannot inline cross-AS memcpy and the libcall path
// cannot handle i32 far pointers in 16-bit mode.
//
//===----------------------------------------------------------------------===//

#include "X86.h"
#include "llvm/IR/Function.h"
#include "llvm/IR/IRBuilder.h"
#include "llvm/IR/IntrinsicInst.h"
#include "llvm/Pass.h"
#include "llvm/TargetParser/Triple.h"

using namespace llvm;

namespace {
class X86ExpandCrossASMemcpy : public FunctionPass {
public:
  static char ID;
  X86ExpandCrossASMemcpy() : FunctionPass(ID) {}

  bool runOnFunction(Function &F) override {
    // Only for IA-16 targets
    if (F.getParent()->getTargetTriple().getArch() != Triple::ia16)
      return false;

    bool Changed = false;
    SmallVector<MemTransferInst *, 4> ToExpand;

    for (auto &BB : F)
      for (auto &I : BB)
        if (auto *MTI = dyn_cast<MemTransferInst>(&I)) {
          unsigned SrcAS = MTI->getSourceAddressSpace();
          unsigned DstAS = MTI->getDestAddressSpace();
          if (SrcAS != DstAS && (SrcAS == 3 || SrcAS == 4 || SrcAS == 6 ||
                                  DstAS == 3 || DstAS == 4 || DstAS == 6))
            ToExpand.push_back(MTI);
        }

    for (auto *MTI : ToExpand) {
      expandMemTransfer(MTI);
      Changed = true;
    }
    return Changed;
  }

private:
  void expandMemTransfer(MemTransferInst *MTI) {
    IRBuilder<> Builder(MTI);
    Value *Dst = MTI->getDest();
    Value *Src = MTI->getSource();
    Value *Len = MTI->getLength();

    // Create a simple byte-at-a-time loop:
    //   for (i = 0; i < len; i++) dst[i] = src[i];
    Function *F = MTI->getFunction();
    BasicBlock *PreBB = MTI->getParent();
    BasicBlock *LoopBB = BasicBlock::Create(F->getContext(), "memcpy.loop", F);
    BasicBlock *ExitBB = PreBB->splitBasicBlock(MTI, "memcpy.done");

    // Replace the terminator of PreBB (unconditional br to ExitBB) with
    // a conditional branch: if len == 0, skip; else enter loop.
    PreBB->getTerminator()->eraseFromParent();
    Builder.SetInsertPoint(PreBB);
    Value *IsZero = Builder.CreateICmpEQ(Len, ConstantInt::get(Len->getType(), 0));
    Builder.CreateCondBr(IsZero, ExitBB, LoopBB);

    // Loop body
    Builder.SetInsertPoint(LoopBB);
    PHINode *Idx = Builder.CreatePHI(Len->getType(), 2, "idx");
    Idx->addIncoming(ConstantInt::get(Len->getType(), 0), PreBB);

    Value *SrcPtr = Builder.CreateInBoundsGEP(Builder.getInt8Ty(), Src, Idx);
    Value *DstPtr = Builder.CreateInBoundsGEP(Builder.getInt8Ty(), Dst, Idx);
    Value *Byte = Builder.CreateLoad(Builder.getInt8Ty(), SrcPtr);
    Builder.CreateStore(Byte, DstPtr);

    Value *NextIdx = Builder.CreateAdd(Idx, ConstantInt::get(Len->getType(), 1));
    Idx->addIncoming(NextIdx, LoopBB);
    Value *Done = Builder.CreateICmpEQ(NextIdx, Len);
    Builder.CreateCondBr(Done, ExitBB, LoopBB);

    // Remove the original memcpy
    MTI->eraseFromParent();
  }
};

char X86ExpandCrossASMemcpy::ID = 0;
} // namespace

FunctionPass *llvm::createX86ExpandCrossASMemcpyPass() {
  return new X86ExpandCrossASMemcpy();
}
