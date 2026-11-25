//===- X86IA16OptimizeZeroStores.cpp - Share local zero stores ------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// In minimum-size IA-16 functions, a run of adjacent word stores of zero to a
// stack object can share one zero register. The transform is limited to
// ordinary, aligned, non-volatile stores whose EFLAGS definitions are dead.
//
//===----------------------------------------------------------------------===//

#include "X86.h"
#include "X86InstrInfo.h"
#include "X86Subtarget.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/CodeGen/MachineBasicBlock.h"
#include "llvm/CodeGen/MachineFunction.h"
#include "llvm/CodeGen/MachineFunctionPass.h"
#include "llvm/CodeGen/MachineInstrBuilder.h"
#include "llvm/CodeGen/MachineMemOperand.h"
#include "llvm/CodeGen/MachinePassManager.h"
#include "llvm/CodeGen/TargetRegisterInfo.h"
#include "llvm/Pass.h"
#include <iterator>

using namespace llvm;

#define DEBUG_TYPE "x86-ia16-optimize-zero-stores"
#define X86_IA16_OPTIMIZE_ZERO_STORES_NAME "X86 IA-16 zero store runs"

namespace {

struct ZeroStoreInfo {
  MachineInstr *MI;
  int FrameIndex;
  int64_t Offset;
};

class X86IA16OptimizeZeroStoresImpl {
public:
  bool run(MachineFunction &MF) const;

private:
  static bool getZeroStoreInfo(MachineInstr &MI, const TargetRegisterInfo &TRI,
                               ZeroStoreInfo &Info);
};

class X86IA16OptimizeZeroStoresLegacy : public MachineFunctionPass {
public:
  static char ID;
  X86IA16OptimizeZeroStoresLegacy() : MachineFunctionPass(ID) {}

  void getAnalysisUsage(AnalysisUsage &AU) const override {
    AU.setPreservesCFG();
    MachineFunctionPass::getAnalysisUsage(AU);
  }

  bool runOnMachineFunction(MachineFunction &MF) override {
    return X86IA16OptimizeZeroStoresImpl().run(MF);
  }

  StringRef getPassName() const override {
    return X86_IA16_OPTIMIZE_ZERO_STORES_NAME;
  }
};

char X86IA16OptimizeZeroStoresLegacy::ID = 0;
} // namespace

INITIALIZE_PASS(X86IA16OptimizeZeroStoresLegacy, DEBUG_TYPE,
                X86_IA16_OPTIMIZE_ZERO_STORES_NAME, false, false)

bool X86IA16OptimizeZeroStoresImpl::getZeroStoreInfo(
    MachineInstr &MI, const TargetRegisterInfo &TRI, ZeroStoreInfo &Info) {
  if (MI.isBundledWithPred() || MI.isBundledWithSucc() ||
      MI.getOpcode() != X86::AND16mi || MI.getNumOperands() < 7 ||
      !MI.getOperand(0).isFI() || !MI.getOperand(1).isImm() ||
      MI.getOperand(1).getImm() != 1 || !MI.getOperand(2).isReg() ||
      MI.getOperand(2).getReg().isValid() || !MI.getOperand(3).isImm() ||
      !MI.getOperand(4).isReg() || MI.getOperand(4).getReg().isValid() ||
      !MI.getOperand(X86::AddrNumOperands).isImm() ||
      MI.getOperand(X86::AddrNumOperands).getImm() != 0 ||
      !MI.registerDefIsDead(X86::EFLAGS, &TRI) || !MI.hasOneMemOperand())
    return false;

  const MachineMemOperand *MMO = *MI.memoperands_begin();
  if (!MMO->isStore() || MMO->isVolatile() || MMO->isAtomic() ||
      MMO->getSize() != LocationSize::precise(2) ||
      MMO->getAlign() < Align(2) || MMO->getAddrSpace() != 2)
    return false;

  Info = {&MI, MI.getOperand(0).getIndex(), MI.getOperand(3).getImm()};
  return true;
}

bool X86IA16OptimizeZeroStoresImpl::run(MachineFunction &MF) const {
  const X86Subtarget &ST = MF.getSubtarget<X86Subtarget>();
  if (!ST.isIA16() || !MF.getFunction().hasMinSize())
    return false;

  const TargetRegisterInfo *TRI = ST.getRegisterInfo();
  const X86InstrInfo *TII = ST.getInstrInfo();
  MachineRegisterInfo &MRI = MF.getRegInfo();
  bool Changed = false;

  for (MachineBasicBlock &MBB : MF) {
    for (auto I = MBB.begin(); I != MBB.end();) {
      ZeroStoreInfo First;
      if (!getZeroStoreInfo(*I, *TRI, First)) {
        ++I;
        continue;
      }

      SmallVector<ZeroStoreInfo, 8> Run;
      Run.push_back(First);
      auto J = std::next(I);
      int Direction = 0;
      int64_t PreviousOffset = First.Offset;
      while (J != MBB.end()) {
        ZeroStoreInfo Next;
        if (!getZeroStoreInfo(*J, *TRI, Next) ||
            Next.FrameIndex != First.FrameIndex)
          break;

        int64_t Difference = Next.Offset - PreviousOffset;
        if (Difference != 2 && Difference != -2)
          break;
        if (Direction && Difference != Direction * 2)
          break;

        Direction = Difference > 0 ? 1 : -1;
        PreviousOffset = Next.Offset;
        Run.push_back(Next);
        ++J;
      }

      // Two stores do not save bytes: the zero idiom costs as much as the
      // immediate byte removed from each store. Require a strict size win.
      if (Run.size() < 3) {
        ++I;
        continue;
      }

      MachineInstr *FirstMI = Run.front().MI;
      Register Zero = MRI.createVirtualRegister(&X86::GR16RegClass);
      BuildMI(MBB, FirstMI, FirstMI->getDebugLoc(), TII->get(X86::MOV16r0),
              Zero);

      auto AfterRun = J;
      for (unsigned Index = 0; Index != Run.size(); ++Index) {
        MachineInstr *OldStore = Run[Index].MI;
        auto NewStore = BuildMI(MBB, OldStore, OldStore->getDebugLoc(),
                                TII->get(X86::MOV16mr));
        for (unsigned Operand = 0; Operand != X86::AddrNumOperands; ++Operand)
          NewStore.add(OldStore->getOperand(Operand));
        NewStore.addReg(Zero);
        NewStore.cloneMemRefs(*OldStore);
        OldStore->eraseFromParent();
      }

      Changed = true;
      I = AfterRun;
    }
  }

  return Changed;
}

PreservedAnalyses
X86IA16OptimizeZeroStoresPass::run(MachineFunction &MF,
                                   MachineFunctionAnalysisManager &MFAM) {
  bool Changed = X86IA16OptimizeZeroStoresImpl().run(MF);
  if (!Changed)
    return PreservedAnalyses::all();

  PreservedAnalyses PA = getMachineFunctionPassPreservedAnalyses();
  PA.preserveSet<CFGAnalyses>();
  return PA;
}

FunctionPass *llvm::createX86IA16OptimizeZeroStoresLegacyPass() {
  return new X86IA16OptimizeZeroStoresLegacy();
}
