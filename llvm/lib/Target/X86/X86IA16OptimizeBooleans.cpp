//===- X86IA16OptimizeBooleans.cpp - IA16 boolean peepholes --------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "X86.h"
#include "X86InstrInfo.h"
#include "X86Subtarget.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/CodeGen/LiveRegUnits.h"
#include "llvm/CodeGen/MachineBasicBlock.h"
#include "llvm/CodeGen/MachineFunction.h"
#include "llvm/CodeGen/MachineFunctionAnalysisManager.h"
#include "llvm/CodeGen/MachineFunctionPass.h"
#include "llvm/CodeGen/MachineInstr.h"
#include "llvm/CodeGen/MachinePassManager.h"
#include "llvm/CodeGen/MachineRegisterInfo.h"
#include "llvm/CodeGen/TargetRegisterInfo.h"
#include "llvm/Pass.h"

using namespace llvm;

#define DEBUG_TYPE "x86-ia16-optimize-booleans"

namespace {
class X86IA16OptimizeBooleansImpl {
public:
  bool run(MachineFunction &MF) const;

private:
  static MachineBasicBlock::iterator previousNonDebug(MachineInstr &MI);
  static bool onlyUsesZeroFlag(MachineInstr &MI, const TargetRegisterInfo *TRI,
                               bool FlagsLiveOut);
  static bool isRedundantBooleanMask(MachineInstr &MI,
                                     const TargetRegisterInfo *TRI);
};

class X86IA16OptimizeBooleansLegacy : public MachineFunctionPass {
public:
  static char ID;
  X86IA16OptimizeBooleansLegacy() : MachineFunctionPass(ID) {}

  void getAnalysisUsage(AnalysisUsage &AU) const override {
    AU.setPreservesCFG();
    MachineFunctionPass::getAnalysisUsage(AU);
  }

  MachineFunctionProperties getRequiredProperties() const override {
    return MachineFunctionProperties().setNoVRegs();
  }

  bool runOnMachineFunction(MachineFunction &MF) override {
    return X86IA16OptimizeBooleansImpl().run(MF);
  }

  StringRef getPassName() const override {
    return "X86 IA16 boolean peepholes";
  }
};
char X86IA16OptimizeBooleansLegacy::ID = 0;
} // namespace

INITIALIZE_PASS(X86IA16OptimizeBooleansLegacy, DEBUG_TYPE,
                "X86 IA16 boolean peepholes", false, false)

FunctionPass *llvm::createX86IA16OptimizeBooleansLegacyPass() {
  return new X86IA16OptimizeBooleansLegacy();
}

MachineBasicBlock::iterator
X86IA16OptimizeBooleansImpl::previousNonDebug(MachineInstr &MI) {
  MachineBasicBlock &MBB = *MI.getParent();
  auto I = MI.getIterator();
  while (I != MBB.begin()) {
    --I;
    if (!I->isDebugInstr())
      return I;
  }
  return MBB.end();
}

bool X86IA16OptimizeBooleansImpl::onlyUsesZeroFlag(
    MachineInstr &MI, const TargetRegisterInfo *TRI, bool FlagsLiveOut) {
  if (FlagsLiveOut)
    return false;

  bool SawZeroFlagUse = false;
  MachineBasicBlock::iterator I = MI.getIterator();
  MachineBasicBlock::iterator E = MI.getParent()->end();
  for (++I; I != E; ++I) {
    if (I->isDebugInstr())
      continue;
    if (I->readsRegister(X86::EFLAGS, TRI)) {
      X86::CondCode CC = X86::getCondFromBranch(*I);
      if (CC != X86::COND_E && CC != X86::COND_NE)
        return false;
      SawZeroFlagUse = true;
    }

    // Stop at the next flag definition, after counting a possible read-modify-
    // write. Any other read above was rejected unless it was an E/NE branch.
    if (I->modifiesRegister(X86::EFLAGS, TRI))
      return SawZeroFlagUse;
  }
  return SawZeroFlagUse;
}

bool X86IA16OptimizeBooleansImpl::isRedundantBooleanMask(
    MachineInstr &MI, const TargetRegisterInfo *TRI) {
  if (MI.getOpcode() != X86::AND16ri || !MI.getOperand(0).isReg() ||
      !MI.getOperand(1).isReg() ||
      MI.getOperand(1).getReg() != MI.getOperand(0).getReg() ||
      !MI.getOperand(2).isImm() || MI.getOperand(2).getImm() != 255)
    return false;

  const MachineOperand *FlagsDef = MI.findRegisterDefOperand(X86::EFLAGS, TRI);
  if (!FlagsDef || !FlagsDef->isDead())
    return false;

  auto IncI = previousNonDebug(MI);
  if (IncI == MI.getParent()->end() || IncI->getOpcode() != X86::INC16r ||
      !IncI->getOperand(0).isReg() ||
      IncI->getOperand(0).getReg() != MI.getOperand(0).getReg() ||
      !IncI->getOperand(1).isReg() ||
      IncI->getOperand(1).getReg() != MI.getOperand(0).getReg() ||
      IncI->isBundledWithPred() || IncI->isBundledWithSucc())
    return false;

  auto SBBI = previousNonDebug(*IncI);
  if (SBBI == MI.getParent()->end() || SBBI->getOpcode() != X86::SBB16rr ||
      !SBBI->getOperand(0).isReg() || !SBBI->getOperand(1).isReg() ||
      !SBBI->getOperand(2).isReg() ||
      SBBI->getOperand(0).getReg() != MI.getOperand(0).getReg() ||
      SBBI->getOperand(1).getReg() != MI.getOperand(0).getReg() ||
      SBBI->getOperand(2).getReg() != MI.getOperand(0).getReg() ||
      SBBI->isBundledWithPred() || SBBI->isBundledWithSucc())
    return false;

  return !MI.isBundledWithPred() && !MI.isBundledWithSucc();
}

bool X86IA16OptimizeBooleansImpl::run(MachineFunction &MF) const {
  const X86Subtarget &STI = MF.getSubtarget<X86Subtarget>();
  const auto &Properties = MF.getProperties();
  if (!STI.isIA16() || !Properties.hasNoVRegs() ||
      !Properties.hasTracksLiveness())
    return false;

  const TargetRegisterInfo *TRI = STI.getRegisterInfo();
  const X86InstrInfo *TII = STI.getInstrInfo();
  bool Changed = false;

  // Keeping the zero definition preserves register-based debug locations
  // that can outlive the instruction where they were established.
  bool HasDebugUseOfAH = false;
  if (MF.getFunction().getSubprogram()) {
    for (MCRegAliasIterator Alias(X86::AH, TRI, true); Alias.isValid();
         ++Alias) {
      if (llvm::any_of(
              MF.getRegInfo().use_instructions(*Alias),
              [](const MachineInstr &MI) { return MI.isDebugValue(); })) {
        HasDebugUseOfAH = true;
        break;
      }
    }
  }

  struct ByteTest {
    MachineInstr *Test;
    MachineInstr *ZeroAH;
    bool RemoveZeroAH;
  };

  for (MachineBasicBlock &MBB : MF) {
    SmallVector<MachineInstr *, 4> RedundantMasks;
    SmallVector<ByteTest, 4> ByteTests;

    LiveRegUnits LiveAfterBlock(*TRI);
    LiveAfterBlock.addLiveOuts(MBB);
    bool FlagsLiveOut = !LiveAfterBlock.available(X86::EFLAGS);
    LiveRegUnits Live = LiveAfterBlock;

    for (auto I = MBB.rbegin(), E = MBB.rend(); I != E; ++I) {
      MachineInstr &MI = *I;
      if (MI.isDebugInstr())
        continue;
      if (MI.isBundledWithPred() || MI.isBundledWithSucc()) {
        Live.stepBackward(MI);
        continue;
      }

      if (isRedundantBooleanMask(MI, TRI))
        RedundantMasks.push_back(&MI);

      if (MI.getOpcode() == X86::TEST16rr && MI.getOperand(0).isReg() &&
          MI.getOperand(1).isReg() && MI.getOperand(0).getReg() == X86::AX &&
          MI.getOperand(1).getReg() == X86::AX &&
          onlyUsesZeroFlag(MI, TRI, FlagsLiveOut)) {
        auto MovI = previousNonDebug(MI);
        if (MovI != MBB.end() && MovI->getOpcode() == X86::MOV8ri &&
            MovI->getOperand(0).isReg() &&
            MovI->getOperand(0).getReg() == X86::AH &&
            MovI->getOperand(1).isImm() && MovI->getOperand(1).getImm() == 0 &&
            !MovI->isBundledWithPred() && !MovI->isBundledWithSucc()) {
          ByteTests.push_back({&MI, &*MovI,
                               Live.available(X86::AH) && !HasDebugUseOfAH &&
                                   !MovI->peekDebugInstrNum()});
        }
      }

      Live.stepBackward(MI);
    }

    for (const ByteTest &Test : ByteTests) {
      if (!Test.Test->getParent() || !Test.ZeroAH->getParent())
        continue;
      Test.Test->setDesc(TII->get(X86::TEST8rr));
      Test.Test->getOperand(0).setReg(X86::AL);
      Test.Test->getOperand(1).setReg(X86::AL);
      if (Test.RemoveZeroAH)
        Test.ZeroAH->eraseFromParent();
      Changed = true;
    }

    for (MachineInstr *Mask : RedundantMasks) {
      if (!Mask->getParent())
        continue;
      MF.substituteDebugValuesForInst(*Mask, *previousNonDebug(*Mask), 1);
      Mask->eraseFromParent();
      Changed = true;
    }
  }

  return Changed;
}

PreservedAnalyses
X86IA16OptimizeBooleansPass::run(MachineFunction &MF,
                                 MachineFunctionAnalysisManager &MFAM) {
  bool Changed = X86IA16OptimizeBooleansImpl().run(MF);
  if (!Changed)
    return PreservedAnalyses::all();

  PreservedAnalyses PA = getMachineFunctionPassPreservedAnalyses();
  PA.preserveSet<CFGAnalyses>();
  return PA;
}
