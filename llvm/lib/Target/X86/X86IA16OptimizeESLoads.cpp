//===- X86IA16OptimizeESLoads.cpp - Remove redundant IA16 ES loads --------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "X86.h"
#include "X86Subtarget.h"
#include "llvm/ADT/DenseMap.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/CodeGen/LivePhysRegs.h"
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
  const MachineFunctionProperties &Properties = MF.getProperties();
  if (!STI.isIA16() || !Properties.hasNoVRegs() ||
      !Properties.hasTracksLiveness())
    return false;

  const TargetRegisterInfo *TRI = STI.getRegisterInfo();
  SmallVector<MachineBasicBlock *, 16> Blocks;
  DenseMap<const MachineBasicBlock *, unsigned> BlockIndex;
  for (MachineBasicBlock &MBB : MF) {
    BlockIndex[&MBB] = Blocks.size();
    Blocks.push_back(&MBB);
  }

  if (Blocks.empty())
    return false;

  auto getESSource = [](const MachineInstr &MI, Register &Source) {
    if (MI.getOpcode() != X86::MOV16sr || MI.getNumOperands() < 2 ||
        !MI.getOperand(0).isReg() || !MI.getOperand(0).isDef() ||
        MI.getOperand(0).getReg() != X86::ES || !MI.getOperand(1).isReg() ||
        MI.getOperand(1).isUndef() ||
        !MI.getOperand(1).getReg().isPhysical())
      return false;
    Source = MI.getOperand(1).getReg();
    return Source.isValid();
  };

  auto isSegmentStateBarrier = [](const MachineInstr &MI) {
    // Calls and inline assembly may affect segment state even if the ordinary
    // register operands do not describe that effect. INT, INT3, and INTO are
    // barriers for the same reason.
    return MI.isCall() || MI.isInlineAsm() || MI.getOpcode() == X86::INT ||
           MI.getOpcode() == X86::INT3 || MI.getOpcode() == X86::INTO;
  };

  auto transferInstruction = [&](const MachineInstr &MI, Register ESSource) {
    // Do not infer a value across a bundle. The member instructions may not
    // describe all of the bundle's effects.
    if (MI.isBundledWithPred() || MI.isBundledWithSucc() ||
        isSegmentStateBarrier(MI))
      return Register();

    Register Source;
    if (getESSource(MI, Source))
      return Source;

    // Any explicit or implicit ES definition invalidates the known value. A
    // write to the source or one of its aliases also makes a later load from
    // that register a potentially different segment value.
    if (MI.modifiesRegister(X86::ES, TRI) ||
        (ESSource.isValid() && MI.modifiesRegister(ESSource, TRI)))
      return Register();
    return ESSource;
  };

  auto transferBlock = [&](const MachineBasicBlock &MBB, Register ESSource) {
    for (const MachineInstr &MI : MBB)
      ESSource = transferInstruction(MI, ESSource);
    return ESSource;
  };

  // Find reachable blocks. Unreachable blocks get no facts from their
  // predecessors and are optimized only using facts local to the block.
  SmallVector<unsigned char, 16> Reachable(Blocks.size(), 0);
  SmallVector<unsigned, 16> Worklist;
  Worklist.push_back(0);
  while (!Worklist.empty()) {
    unsigned Index = Worklist.pop_back_val();
    if (Reachable[Index])
      continue;
    Reachable[Index] = true;
    for (MachineBasicBlock *Succ : Blocks[Index]->successors())
      Worklist.push_back(BlockIndex.lookup(Succ));
  }

  // Compute the ES/source equality that is true on every incoming path.
  // An invalid Register is the conservative unknown fact. An uncomputed
  // predecessor is treated as the meet identity until its output is known,
  // which lets loops converge from their entry edges without assuming that a
  // backedge preserves ES.
  SmallVector<Register, 16> OutFact(Blocks.size());
  SmallVector<unsigned char, 16> OutKnown(Blocks.size(), 0);
  bool DataflowChanged;
  do {
    DataflowChanged = false;
    for (unsigned Index = 0; Index != Blocks.size(); ++Index) {
      if (!Reachable[Index])
        continue;

      MachineBasicBlock &MBB = *Blocks[Index];
      Register InFact;
      bool HaveInFact = Index == 0; // Function entry starts unknown.
      for (MachineBasicBlock *Pred : MBB.predecessors()) {
        unsigned PredIndex = BlockIndex.lookup(Pred);
        if (!Reachable[PredIndex] || !OutKnown[PredIndex])
          continue;
        if (!HaveInFact) {
          InFact = OutFact[PredIndex];
          HaveInFact = true;
        } else if (InFact != OutFact[PredIndex]) {
          InFact = Register();
        }
      }
      if (!HaveInFact)
        continue;

      Register NewOutFact = transferBlock(MBB, InFact);
      if (!OutKnown[Index] || OutFact[Index] != NewOutFact) {
        OutFact[Index] = NewOutFact;
        OutKnown[Index] = true;
        DataflowChanged = true;
      }
    }
  } while (DataflowChanged);

  auto getInFact = [&](unsigned Index) {
    Register InFact;
    bool HaveInFact = Index == 0; // Include the function-entry boundary.
    for (MachineBasicBlock *Pred : Blocks[Index]->predecessors()) {
      unsigned PredIndex = BlockIndex.lookup(Pred);
      if (!Reachable[PredIndex])
        continue;
      if (!OutKnown[PredIndex]) {
        // This should only occur for unreachable blocks, but stay conservative
        // if the CFG contains an unusual predecessor shape.
        InFact = Register();
        HaveInFact = true;
      } else if (!HaveInFact) {
        InFact = OutFact[PredIndex];
        HaveInFact = true;
      } else if (InFact != OutFact[PredIndex]) {
        InFact = Register();
      }
    }
    return InFact;
  };

  bool Changed = false;
  bool RemovedCrossBlockLoad = false;

  for (unsigned Index = 0; Index != Blocks.size(); ++Index) {
    MachineBasicBlock &MBB = *Blocks[Index];
    Register ESSource = Reachable[Index] ? getInFact(Index) : Register();
    const bool HasIncomingFact = ESSource.isValid();
    MachineInstr *LastESDef = nullptr;
    SmallVector<MachineOperand *, 2> KilledESUses;
    for (auto I = MBB.begin(); I != MBB.end();) {
      MachineInstr &MI = *I++;

      if (MI.isBundledWithPred() || MI.isBundledWithSucc() ||
          isSegmentStateBarrier(MI)) {
        ESSource = transferInstruction(MI, ESSource);
        LastESDef = nullptr;
        KilledESUses.clear();
        continue;
      }

      Register Source;
      if (getESSource(MI, Source)) {
        if (ESSource == Source) {
          // The reaching definition may be in a predecessor. Same-block
          // definitions and killed uses can be repaired here; cross-block
          // liveness is recomputed below after all removals are known.
          if (LastESDef)
            for (MachineOperand &MO : LastESDef->operands())
              if (MO.isReg() && MO.isDef() &&
                  TRI->regsOverlap(MO.getReg(), X86::ES))
                MO.setIsDead(false);
          for (MachineOperand *Use : KilledESUses)
            Use->setIsKill(false);
          KilledESUses.clear();

          if (HasIncomingFact && !LastESDef)
            RemovedCrossBlockLoad = true;
          MI.eraseFromParent();
          Changed = true;
        } else {
          ESSource = Source;
          LastESDef = &MI;
          KilledESUses.clear();
        }
        continue;
      }

      if (MI.modifiesRegister(X86::ES, TRI)) {
        ESSource = transferInstruction(MI, ESSource);
        LastESDef = nullptr;
        KilledESUses.clear();
        continue;
      }

      if (LastESDef)
        for (MachineOperand &MO : MI.operands())
          if (MO.isReg() && MO.isUse() && MO.isKill() &&
              TRI->regsOverlap(MO.getReg(), X86::ES))
            KilledESUses.push_back(&MO);

      ESSource = transferInstruction(MI, ESSource);
    }
  }

  if (RemovedCrossBlockLoad && MF.getProperties().hasNoVRegs() &&
      MF.getProperties().hasTracksLiveness()) {
    // Removing a load can make ES live-in on the successor and across one or
    // more CFG edges. Recompute block live-ins to a fixed point, then repair
    // physical-register dead/kill flags using the resulting edge liveness.
    fullyRecomputeLiveIns(Blocks);
    for (MachineBasicBlock *MBB : Blocks)
      recomputeLivenessFlags(*MBB);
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
