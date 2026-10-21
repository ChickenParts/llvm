//===- X86IA16ReturnIslands.cpp - IA16 return island placement -------===//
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
#include "llvm/CodeGen/MachineBasicBlock.h"
#include "llvm/CodeGen/MachineFunction.h"
#include "llvm/CodeGen/MachineFunctionPass.h"
#include "llvm/CodeGen/MachineInstr.h"
#include "llvm/CodeGen/MachinePassManager.h"
#include "llvm/IR/Attributes.h"
#include "llvm/IR/Function.h"
#include "llvm/Pass.h"
#include <cstdint>
#include <iterator>
#include <optional>
#include <utility>
#include <vector>

using namespace llvm;

#define DEBUG_TYPE "x86-ia16-return-islands"

namespace {

// This pass intentionally recognizes only a small set of 8086 encodings.
// The range calculation must agree with MC relaxation, so an instruction
// without an explicitly verified size makes the whole function ineligible.
static std::optional<unsigned> getKnownIA16Size(const MachineInstr &MI) {
  switch (MI.getOpcode()) {
  case X86::CALLpcrel16:
    return 3;
  case X86::JCC_1:
    return 2;
  case X86::MOV16ri:
    return 3;
  case X86::MOV16rr:
    return 2;
  case X86::MOV16rm: {
    // The supported frame load is MOV r16, [BP + disp8] with the default SS
    // segment. Keep this narrow: even an explicit SS override emits a prefix.
    if (MI.getNumExplicitOperands() != 6)
      return std::nullopt;
    const MachineOperand &Base = MI.getOperand(1 + X86::AddrBaseReg);
    const MachineOperand &Scale = MI.getOperand(1 + X86::AddrScaleAmt);
    const MachineOperand &Index = MI.getOperand(1 + X86::AddrIndexReg);
    const MachineOperand &Disp = MI.getOperand(1 + X86::AddrDisp);
    const MachineOperand &Segment = MI.getOperand(1 + X86::AddrSegmentReg);
    if (!Base.isReg() || Base.getReg() != X86::BP || !Scale.isImm() ||
        Scale.getImm() != 1 || !Index.isReg() || Index.getReg().isValid() ||
        !Disp.isImm() || Disp.getImm() < -128 || Disp.getImm() > 127 ||
        !Segment.isReg() || Segment.getReg().isValid())
      return std::nullopt;
    return 3;
  }
  case X86::POP16r:
  case X86::PUSH16r:
    return 1;
  case X86::RET16:
    // Return-value registers are explicit MI uses but add no encoded bytes.
    for (unsigned I = 0; I < MI.getNumExplicitOperands(); ++I) {
      const MachineOperand &MO = MI.getOperand(I);
      if (!MO.isReg() || !MO.isUse() || !MO.getReg().isPhysical())
        return std::nullopt;
    }
    return 1;
  case X86::TEST16rr:
    return 2;
  default:
    return std::nullopt;
  }
}

struct BlockInfo {
  MachineBasicBlock *MBB = nullptr;
  MachineInstr *Branch = nullptr;
  unsigned FixedSize = 0;
};

struct LayoutResult {
  uint64_t Size = 0;
  std::vector<bool> Relaxed;
};

static bool isInRel8Range(int64_t Displacement) {
  return Displacement >= -128 && Displacement <= 127;
}

// Compute the final sizes under the same monotonic short-branch relaxation
// policy used by MC.  The synthetic block, when present, contains only the
// copied return tail and is inserted directly after InsertAfter.
static std::optional<LayoutResult>
measureLayout(const std::vector<BlockInfo> &Blocks, unsigned ReturnIndex,
              unsigned InsertAfter, unsigned IslandSize, unsigned SelectedStart,
              unsigned SelectedEnd, bool Transform) {
  const unsigned NumBranches = ReturnIndex - 1;
  std::vector<int> OriginalToLayout(ReturnIndex + 1, -1);
  std::vector<int> LayoutToOriginal;
  LayoutToOriginal.reserve(Blocks.size() + (Transform ? 1 : 0));

  int IslandIndex = -1;
  for (unsigned I = 0; I <= ReturnIndex; ++I) {
    OriginalToLayout[I] = LayoutToOriginal.size();
    LayoutToOriginal.push_back(I);
    if (Transform && I == InsertAfter) {
      IslandIndex = LayoutToOriginal.size();
      LayoutToOriginal.push_back(-1);
    }
  }

  std::vector<int> BranchTargets(NumBranches, OriginalToLayout[ReturnIndex]);
  if (Transform) {
    if (IslandIndex < 0 || SelectedEnd >= NumBranches ||
        SelectedStart > SelectedEnd)
      return std::nullopt;
    for (unsigned I = SelectedStart; I < SelectedEnd; ++I)
      BranchTargets[I] = IslandIndex;
    BranchTargets[SelectedEnd] = OriginalToLayout[SelectedEnd + 1];
  }

  std::vector<bool> Relaxed(NumBranches, false);
  LayoutResult Result;
  for (unsigned Iteration = 0; Iteration <= NumBranches; ++Iteration) {
    std::vector<uint64_t> Starts(LayoutToOriginal.size());
    std::vector<uint64_t> BranchStarts(NumBranches);
    uint64_t Offset = 0;
    for (unsigned LI = 0; LI < LayoutToOriginal.size(); ++LI) {
      Starts[LI] = Offset;
      int Original = LayoutToOriginal[LI];
      if (Original < 0) {
        Offset += IslandSize;
        continue;
      }
      const BlockInfo &BI = Blocks[Original];
      if (BI.Branch) {
        BranchStarts[Original] = Offset + BI.FixedSize;
        Offset += BI.FixedSize + (Relaxed[Original] ? 5 : 2);
      } else {
        Offset += BI.FixedSize;
      }
    }

    bool Changed = false;
    for (unsigned I = 0; I < NumBranches; ++I) {
      int Target = BranchTargets[I];
      if (Target < 0 || static_cast<unsigned>(Target) >= Starts.size())
        return std::nullopt;
      if (Relaxed[I]) {
        int64_t NearDisp = static_cast<int64_t>(Starts[Target]) -
                           static_cast<int64_t>(BranchStarts[I] + 5);
        if (NearDisp < -32768 || NearDisp > 32767)
          return std::nullopt;
        continue;
      }
      int64_t Disp = static_cast<int64_t>(Starts[Target]) -
                     static_cast<int64_t>(BranchStarts[I] + 2);
      if (!isInRel8Range(Disp)) {
        Relaxed[I] = true;
        Changed = true;
      }
    }
    if (!Changed) {
      Result.Size = Offset;
      Result.Relaxed = std::move(Relaxed);
      return Result;
    }
  }
  return std::nullopt;
}

class X86IA16ReturnIslandsImpl {
public:
  bool run(MachineFunction &MF) const;
};

class X86IA16ReturnIslandsLegacy : public MachineFunctionPass {
public:
  static char ID;
  X86IA16ReturnIslandsLegacy() : MachineFunctionPass(ID) {}

  void getAnalysisUsage(AnalysisUsage &AU) const override {
    MachineFunctionPass::getAnalysisUsage(AU);
  }

  MachineFunctionProperties getRequiredProperties() const override {
    return MachineFunctionProperties().setNoVRegs();
  }

  bool runOnMachineFunction(MachineFunction &MF) override {
    return X86IA16ReturnIslandsImpl().run(MF);
  }

  StringRef getPassName() const override {
    return "IA16 short-return island placement";
  }
};

char X86IA16ReturnIslandsLegacy::ID = 0;

} // namespace

INITIALIZE_PASS(X86IA16ReturnIslandsLegacy, DEBUG_TYPE,
                "IA16 short-return island placement", false, false)

bool X86IA16ReturnIslandsImpl::run(MachineFunction &MF) const {
  const X86Subtarget &STI = MF.getSubtarget<X86Subtarget>();
  const Function &F = MF.getFunction();
  if (!STI.isIA16() || STI.hasISA386() || !F.hasMinSize() ||
      !F.doesNotThrow() || F.hasPersonalityFn() || F.hasUWTable() ||
      MF.hasBBSections() || MF.size() < 4)
    return false;

  // CFI and exception edges can make a copied frame-destroy sequence unsafe.
  for (const MachineBasicBlock &MBB : MF)
    for (const MachineInstr &MI : MBB)
      if (MI.isCFIInstruction())
        return false;

  SmallVector<MachineBasicBlock *, 16> LayoutBlocks;
  for (MachineBasicBlock &MBB : MF)
    LayoutBlocks.push_back(&MBB);
  MachineBasicBlock *ReturnBB = LayoutBlocks.back();
  if (!ReturnBB->isReturnBlock() || !ReturnBB->succ_empty() ||
      ReturnBB->isEHPad() || ReturnBB->isEHFuncletEntry() ||
      ReturnBB->hasAddressTaken() || ReturnBB->isInlineAsmBrIndirectTarget() ||
      ReturnBB->getAlignment().value() != 1)
    return false;

  // The shared tail must be a uniform sequence of callee restores and RET.
  SmallVector<MachineInstr *, 4> Tail;
  unsigned TailSize = 0;
  bool SawReturn = false;
  for (MachineInstr &MI : *ReturnBB) {
    if (MI.isDebugInstr())
      continue;
    if (MI.isMetaInstruction() || MI.isBundledWithPred() ||
        MI.isBundledWithSucc())
      return false;
    if (MI.getOpcode() == X86::RET16) {
      if (SawReturn)
        return false;
      SawReturn = true;
    } else if (SawReturn || MI.getOpcode() != X86::POP16r ||
               MI.getNumExplicitOperands() != 1 || !MI.getOperand(0).isReg() ||
               MI.getOperand(0).getReg() == X86::SP) {
      return false;
    }
    std::optional<unsigned> Size = getKnownIA16Size(MI);
    if (!Size)
      return false;
    TailSize += *Size;
    Tail.push_back(&MI);
  }
  if (!SawReturn || Tail.empty())
    return false;

  std::vector<BlockInfo> Blocks;
  Blocks.reserve(MF.size());
  const unsigned ReturnIndex = MF.size() - 1;
  for (unsigned I = 0; I < ReturnIndex; ++I) {
    MachineBasicBlock *MBB = LayoutBlocks[I];
    if (MBB->getAlignment().value() != 1 || MBB->isEHPad() ||
        MBB->isEHFuncletEntry() || MBB->hasAddressTaken() ||
        MBB->isInlineAsmBrIndirectTarget())
      return false;

    BlockInfo BI;
    BI.MBB = MBB;
    for (MachineInstr &MI : *MBB) {
      if (MI.isDebugInstr())
        continue;
      if (MI.isMetaInstruction() || MI.isBundledWithPred() ||
          MI.isBundledWithSucc())
        return false;
      if (MI.isTerminator()) {
        if (BI.Branch || MI.getOpcode() != X86::JCC_1 ||
            X86::getCondFromBranch(MI) == X86::COND_INVALID)
          return false;
        int TargetOp = -1;
        for (unsigned Op = 0; Op < MI.getNumOperands(); ++Op)
          if (MI.getOperand(Op).isMBB()) {
            if (TargetOp >= 0)
              return false;
            TargetOp = Op;
          }
        if (TargetOp < 0 || MI.getOperand(TargetOp).getMBB() != ReturnBB)
          return false;
        int CondOp =
            X86::getCondSrcNoFromDesc(MI.getDesc()) + MI.getDesc().getNumDefs();
        if (CondOp < 0 || !MI.getOperand(CondOp).isImm())
          return false;
        BI.Branch = &MI;
      } else {
        std::optional<unsigned> Size = getKnownIA16Size(MI);
        if (!Size)
          return false;
        BI.FixedSize += *Size;
      }
    }

    MachineBasicBlock *LayoutNext =
        I + 1 < MF.size() ? LayoutBlocks[I + 1] : nullptr;
    if (BI.Branch) {
      if (!LayoutNext || MBB->succ_size() != 2 || !MBB->isSuccessor(ReturnBB) ||
          !MBB->isSuccessor(LayoutNext))
        return false;
    } else {
      // Exactly one final block may fall through to the shared tail.
      if (I != ReturnIndex - 1 || MBB->succ_size() != 1 ||
          !MBB->isSuccessor(ReturnBB))
        return false;
    }
    Blocks.push_back(BI);
  }
  Blocks.push_back({ReturnBB, nullptr, TailSize});

  unsigned NumCandidates = ReturnIndex - 1;
  if (NumCandidates < 2 || !Blocks[ReturnIndex - 1].MBB->succ_size())
    return false;

  std::optional<LayoutResult> Before =
      measureLayout(Blocks, ReturnIndex, 0, 0, 0, 0, false);
  if (!Before)
    return false;

  unsigned BestStart = 0;
  unsigned BestEnd = 0;
  uint64_t BestSaving = 0;
  for (unsigned Start = 0; Start + 1 < NumCandidates; ++Start) {
    if (!Before->Relaxed[Start])
      continue;
    for (unsigned End = Start + 1; End < NumCandidates; ++End) {
      if (!Before->Relaxed[End])
        break;
      std::optional<LayoutResult> After =
          measureLayout(Blocks, ReturnIndex, End, TailSize, Start, End, true);
      if (!After || After->Relaxed[Start] || After->Relaxed[End])
        continue;
      bool RangeIsShort = true;
      for (unsigned I = Start + 1; I < End; ++I)
        if (After->Relaxed[I])
          RangeIsShort = false;
      if (!RangeIsShort)
        continue;
      if (After->Size < Before->Size &&
          Before->Size - After->Size > BestSaving) {
        BestSaving = Before->Size - After->Size;
        BestStart = Start;
        BestEnd = End;
      }
    }
  }
  if (!BestSaving)
    return false;

  MachineBasicBlock *Endpoint = Blocks[BestEnd].MBB;
  MachineBasicBlock *Continuation = Blocks[BestEnd + 1].MBB;
  MachineInstr *EndpointBranch = Blocks[BestEnd].Branch;
  std::optional<BranchProbability> ReturnProbability;
  if (Endpoint->hasSuccessorProbabilities())
    for (MachineBasicBlock::const_succ_iterator I = Endpoint->succ_begin(),
                                                E = Endpoint->succ_end();
         I != E; ++I)
      if (*I == ReturnBB) {
        ReturnProbability = Endpoint->getSuccProbability(I);
        break;
      }
  int CondOp = X86::getCondSrcNoFromDesc(EndpointBranch->getDesc()) +
               EndpointBranch->getDesc().getNumDefs();
  if (CondOp < 0 || !EndpointBranch->getOperand(CondOp).isImm())
    return false;

  MachineBasicBlock *Island = MF.CreateMachineBasicBlock();
  MF.insert(std::next(Endpoint->getIterator()), Island);
  for (const MachineBasicBlock::RegisterMaskPair &LiveIn :
       ReturnBB->getLiveIns())
    Island->addLiveIn(LiveIn);
  Island->sortUniqueLiveIns();
  for (MachineInstr *MI : Tail)
    Island->push_back(MF.CloneMachineInstr(MI));

  for (unsigned I = BestStart; I < BestEnd; ++I) {
    MachineBasicBlock *MBB = Blocks[I].MBB;
    MachineInstr *Branch = Blocks[I].Branch;
    for (MachineOperand &MO : Branch->operands())
      if (MO.isMBB() && MO.getMBB() == ReturnBB) {
        MO.setMBB(Island);
        break;
      }
    MBB->replaceSuccessor(ReturnBB, Island);
  }

  X86::CondCode CC = X86::getCondFromBranch(*EndpointBranch);
  EndpointBranch->getOperand(CondOp).setImm(
      X86::GetOppositeBranchCondition(CC));
  for (MachineOperand &MO : EndpointBranch->operands())
    if (MO.isMBB() && MO.getMBB() == ReturnBB) {
      MO.setMBB(Continuation);
      break;
    }
  Endpoint->removeSuccessor(ReturnBB);
  if (ReturnProbability)
    Endpoint->addSuccessor(Island, *ReturnProbability);
  else
    Endpoint->addSuccessorWithoutProb(Island);
  return true;
}

PreservedAnalyses
X86IA16ReturnIslandsPass::run(MachineFunction &MF,
                              MachineFunctionAnalysisManager &) {
  if (!X86IA16ReturnIslandsImpl().run(MF))
    return PreservedAnalyses::all();
  return PreservedAnalyses::none();
}

FunctionPass *llvm::createX86IA16ReturnIslandsLegacyPass() {
  return new X86IA16ReturnIslandsLegacy();
}
