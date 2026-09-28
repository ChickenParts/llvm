//===- X86IA16OptimizeESLoads.cpp - Remove redundant IA16 ES loads --------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "X86.h"
#include "X86Subtarget.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/CodeGen/MachineBasicBlock.h"
#include "llvm/CodeGen/MachineFunction.h"
#include "llvm/CodeGen/MachineFunctionPass.h"
#include "llvm/CodeGen/MachineInstr.h"
#include "llvm/CodeGen/MachinePassManager.h"
#include "llvm/CodeGen/TargetRegisterInfo.h"
#include "llvm/Pass.h"
#include <iterator>

using namespace llvm;

#define DEBUG_TYPE "x86-ia16-optimize-es-loads"
#define X86_IA16_OPTIMIZE_ES_LOADS_NAME "X86 IA16 redundant ES load pass"

namespace {
class X86IA16OptimizeESLoadsImpl {
public:
  bool run(MachineFunction &MF) const;
};

class X86IA16OptimizeESLoadsLegacy : public MachineFunctionPass {
public:
  static char ID;
  X86IA16OptimizeESLoadsLegacy() : MachineFunctionPass(ID) {}

  void getAnalysisUsage(AnalysisUsage &AU) const override {
    AU.setPreservesCFG();
    MachineFunctionPass::getAnalysisUsage(AU);
  }

  MachineFunctionProperties getRequiredProperties() const override {
    return MachineFunctionProperties().setNoVRegs();
  }

  bool runOnMachineFunction(MachineFunction &MF) override {
    return X86IA16OptimizeESLoadsImpl().run(MF);
  }

  StringRef getPassName() const override {
    return X86_IA16_OPTIMIZE_ES_LOADS_NAME;
  }
};
char X86IA16OptimizeESLoadsLegacy::ID = 0;
} // namespace

INITIALIZE_PASS(X86IA16OptimizeESLoadsLegacy, DEBUG_TYPE,
                X86_IA16_OPTIMIZE_ES_LOADS_NAME, false, false)

bool X86IA16OptimizeESLoadsImpl::run(MachineFunction &MF) const {
  const X86Subtarget &STI = MF.getSubtarget<X86Subtarget>();
  if (!STI.isIA16())
    return false;

  const TargetRegisterInfo *TRI = STI.getRegisterInfo();
  bool Changed = false;

  // Keep facts local to a block. In particular, a predecessor's ES value is
  // not enough to prove the value at a join without data-flow analysis.
  for (MachineBasicBlock &MBB : MF) {
    Register ESSource;
    MachineInstr *LastESDef = nullptr;
    SmallVector<MachineOperand *, 2> KilledESUses;
    for (auto I = MBB.begin(); I != MBB.end();) {
      MachineInstr &MI = *I++;

      auto ResetESState = [&]() {
        ESSource = Register();
        LastESDef = nullptr;
        KilledESUses.clear();
      };

      // Do not unlink instructions from a bundle. Resetting here is
      // conservative across both the bundle and its internal instructions.
      if (MI.isBundledWithPred() || MI.isBundledWithSucc()) {
        ResetESState();
        continue;
      }

      // Calls and inline assembly may affect segment state even if the
      // ordinary register operands do not describe that effect. INT, INT3,
      // and INTO are also barriers: their handlers may change ES, but these
      // instructions do not model that clobber in their descriptors.
      if (MI.isCall() || MI.isInlineAsm() || MI.getOpcode() == X86::INT ||
          MI.getOpcode() == X86::INT3 || MI.getOpcode() == X86::INTO) {
        ResetESState();
        continue;
      }

      if (MI.getOpcode() == X86::MOV16sr && MI.getNumOperands() >= 2 &&
          MI.getOperand(0).isReg() && MI.getOperand(0).isDef() &&
          MI.getOperand(0).getReg() == X86::ES && MI.getOperand(1).isReg() &&
          !MI.getOperand(1).isUndef() &&
          MI.getOperand(1).getReg().isPhysical()) {
        Register Source = MI.getOperand(1).getReg();
        if (ESSource == Source) {
          // The removed definition extends the previous ES value's live
          // range. Repair the physical-register liveness flags for that value.
          if (LastESDef)
            for (MachineOperand &MO : LastESDef->operands())
              if (MO.isReg() && MO.isDef() &&
                  TRI->regsOverlap(MO.getReg(), X86::ES))
                MO.setIsDead(false);
          for (MachineOperand *Use : KilledESUses)
            Use->setIsKill(false);
          KilledESUses.clear();
          MI.eraseFromParent();
          Changed = true;
        } else {
          ESSource = Source;
          LastESDef = &MI;
          KilledESUses.clear();
        }
        continue;
      }

      // Any explicit or implicit ES definition invalidates the known value.
      // A write to the source or one of its aliases also makes a later load
      // from that register a potentially different segment value.
      if (MI.modifiesRegister(X86::ES, TRI)) {
        ResetESState();
        continue;
      }

      if (ESSource.isValid() && MI.modifiesRegister(ESSource, TRI))
        ESSource = Register();

      if (LastESDef)
        for (MachineOperand &MO : MI.operands())
          if (MO.isReg() && MO.isUse() && MO.isKill() &&
              TRI->regsOverlap(MO.getReg(), X86::ES))
            KilledESUses.push_back(&MO);
    }
  }

  return Changed;
}

PreservedAnalyses
X86IA16OptimizeESLoadsPass::run(MachineFunction &MF,
                                MachineFunctionAnalysisManager &MFAM) {
  bool Changed = X86IA16OptimizeESLoadsImpl().run(MF);
  if (!Changed)
    return PreservedAnalyses::all();

  PreservedAnalyses PA = getMachineFunctionPassPreservedAnalyses();
  PA.preserveSet<CFGAnalyses>();
  return PA;
}

FunctionPass *llvm::createX86IA16OptimizeESLoadsLegacyPass() {
  return new X86IA16OptimizeESLoadsLegacy();
}
