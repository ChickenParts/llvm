//===------- X86ExpandPseudo.cpp - Expand pseudo instructions -------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// This file contains a pass that expands pseudo instructions into target
// instructions to allow proper scheduling, if-conversion, other late
// optimizations, or simply the encoding of the instructions.
//
//===----------------------------------------------------------------------===//

#include "X86.h"
#include "X86FrameLowering.h"
#include "X86IA16CallUtils.h"
#include "X86InstrInfo.h"
#include "X86MachineFunctionInfo.h"
#include "MCTargetDesc/X86BaseInfo.h"
#include "X86Subtarget.h"
#include "llvm/CodeGen/LivePhysRegs.h"
#include "llvm/CodeGen/MachineDominators.h"
#include "llvm/CodeGen/MachineFunctionAnalysisManager.h"
#include "llvm/CodeGen/MachineFunctionPass.h"
#include "llvm/CodeGen/MachineInstrBuilder.h"
#include "llvm/CodeGen/MachinePassManager.h"
#include "llvm/CodeGen/Passes.h" // For IDs of passes that are preserved.
#include "llvm/IR/Analysis.h"
#include "llvm/IR/EHPersonalities.h"
#include "llvm/IR/GlobalValue.h"
#include "llvm/Support/ErrorHandling.h"
#include "llvm/Target/TargetMachine.h"
#include <tuple>
#include <utility>
using namespace llvm;

#define DEBUG_TYPE "x86-expand-pseudo"
#define X86_EXPAND_PSEUDO_NAME "X86 pseudo instruction expansion pass"

namespace {
class X86ExpandPseudoImpl {
public:
  const X86Subtarget *STI = nullptr;
  const X86InstrInfo *TII = nullptr;
  const X86RegisterInfo *TRI = nullptr;
  const X86MachineFunctionInfo *X86FI = nullptr;
  const X86FrameLowering *X86FL = nullptr;
  bool CFGChanged = false;

  bool runOnMachineFunction(MachineFunction &MF);

private:
  void expandICallBranchFunnel(MachineBasicBlock *MBB,
                               MachineBasicBlock::iterator MBBI);
  void expandCALL_RVMARKER(MachineBasicBlock &MBB,
                           MachineBasicBlock::iterator MBBI);
  bool expandMI(MachineBasicBlock &MBB, MachineBasicBlock::iterator MBBI);
  bool expandMBB(MachineBasicBlock &MBB);

  /// This function expands pseudos which affects control flow.
  /// It is done in separate pass to simplify blocks navigation in main
  /// pass(calling expandMBB).
  bool expandPseudosWhichAffectControlFlow(MachineFunction &MF);

  /// Expand X86::VASTART_SAVE_XMM_REGS into set of xmm copying instructions,
  /// placed into separate block guarded by check for al register(for SystemV
  /// abi).
  void expandVastartSaveXmmRegs(
      MachineBasicBlock *EntryBlk,
      MachineBasicBlock::iterator VAStartPseudoInstr) const;
};

class X86ExpandPseudoLegacy : public MachineFunctionPass {
public:
  static char ID;
  X86ExpandPseudoLegacy() : MachineFunctionPass(ID) {}

  void getAnalysisUsage(AnalysisUsage &AU) const override {
    AU.setPreservesCFG();
    MachineFunctionPass::getAnalysisUsage(AU);
  }

  bool runOnMachineFunction(MachineFunction &MF) override;

  MachineFunctionProperties getRequiredProperties() const override {
    return MachineFunctionProperties().setNoVRegs();
  }

  StringRef getPassName() const override {
    return "X86 pseudo instruction expansion pass";
  }
};
char X86ExpandPseudoLegacy::ID = 0;
} // End anonymous namespace.

INITIALIZE_PASS(X86ExpandPseudoLegacy, DEBUG_TYPE, X86_EXPAND_PSEUDO_NAME,
                false, false)

void X86ExpandPseudoImpl::expandICallBranchFunnel(
    MachineBasicBlock *MBB, MachineBasicBlock::iterator MBBI) {
  CFGChanged = true;
  MachineBasicBlock *JTMBB = MBB;
  MachineInstr *JTInst = &*MBBI;
  MachineFunction *MF = MBB->getParent();
  const BasicBlock *BB = MBB->getBasicBlock();
  auto InsPt = MachineFunction::iterator(MBB);
  ++InsPt;

  std::vector<std::pair<MachineBasicBlock *, unsigned>> TargetMBBs;
  const DebugLoc &DL = JTInst->getDebugLoc();
  MachineOperand Selector = JTInst->getOperand(0);
  const GlobalValue *CombinedGlobal = JTInst->getOperand(1).getGlobal();

  auto CmpTarget = [&](unsigned Target) {
    if (Selector.isReg())
      MBB->addLiveIn(Selector.getReg());
    BuildMI(*MBB, MBBI, DL, TII->get(X86::LEA64r), X86::R11)
        .addReg(X86::RIP)
        .addImm(1)
        .addReg(0)
        .addGlobalAddress(CombinedGlobal,
                          JTInst->getOperand(2 + 2 * Target).getImm())
        .addReg(0);
    BuildMI(*MBB, MBBI, DL, TII->get(X86::CMP64rr))
        .add(Selector)
        .addReg(X86::R11);
  };

  auto CreateMBB = [&]() {
    auto *NewMBB = MF->CreateMachineBasicBlock(BB);
    MBB->addSuccessor(NewMBB);
    if (!MBB->isLiveIn(X86::EFLAGS))
      MBB->addLiveIn(X86::EFLAGS);
    return NewMBB;
  };

  auto EmitCondJump = [&](unsigned CC, MachineBasicBlock *ThenMBB) {
    BuildMI(*MBB, MBBI, DL, TII->get(X86::JCC_1)).addMBB(ThenMBB).addImm(CC);

    auto *ElseMBB = CreateMBB();
    MF->insert(InsPt, ElseMBB);
    MBB = ElseMBB;
    MBBI = MBB->end();
  };

  auto EmitCondJumpTarget = [&](unsigned CC, unsigned Target) {
    auto *ThenMBB = CreateMBB();
    TargetMBBs.push_back({ThenMBB, Target});
    EmitCondJump(CC, ThenMBB);
  };

  auto EmitTailCall = [&](unsigned Target) {
    BuildMI(*MBB, MBBI, DL, TII->get(X86::TAILJMPd64))
        .add(JTInst->getOperand(3 + 2 * Target));
  };

  std::function<void(unsigned, unsigned)> EmitBranchFunnel =
      [&](unsigned FirstTarget, unsigned NumTargets) {
    if (NumTargets == 1) {
      EmitTailCall(FirstTarget);
      return;
    }

    if (NumTargets == 2) {
      CmpTarget(FirstTarget + 1);
      EmitCondJumpTarget(X86::COND_B, FirstTarget);
      EmitTailCall(FirstTarget + 1);
      return;
    }

    if (NumTargets < 6) {
      CmpTarget(FirstTarget + 1);
      EmitCondJumpTarget(X86::COND_B, FirstTarget);
      EmitCondJumpTarget(X86::COND_E, FirstTarget + 1);
      EmitBranchFunnel(FirstTarget + 2, NumTargets - 2);
      return;
    }

    auto *ThenMBB = CreateMBB();
    CmpTarget(FirstTarget + (NumTargets / 2));
    EmitCondJump(X86::COND_B, ThenMBB);
    EmitCondJumpTarget(X86::COND_E, FirstTarget + (NumTargets / 2));
    EmitBranchFunnel(FirstTarget + (NumTargets / 2) + 1,
                  NumTargets - (NumTargets / 2) - 1);

    MF->insert(InsPt, ThenMBB);
    MBB = ThenMBB;
    MBBI = MBB->end();
    EmitBranchFunnel(FirstTarget, NumTargets / 2);
  };

  EmitBranchFunnel(0, (JTInst->getNumOperands() - 2) / 2);
  for (auto P : TargetMBBs) {
    MF->insert(InsPt, P.first);
    BuildMI(P.first, DL, TII->get(X86::TAILJMPd64))
        .add(JTInst->getOperand(3 + 2 * P.second));
  }
  JTMBB->erase(JTInst);
}

void X86ExpandPseudoImpl::expandCALL_RVMARKER(
    MachineBasicBlock &MBB, MachineBasicBlock::iterator MBBI) {
  // Expand CALL_RVMARKER pseudo to call instruction, followed by the special
  //"movq %rax, %rdi" marker.
  MachineInstr &MI = *MBBI;

  MachineInstr *OriginalCall;
  assert((MI.getOperand(1).isGlobal() || MI.getOperand(1).isReg()) &&
         "invalid operand for regular call");
  unsigned Opc = -1;
  if (MI.getOpcode() == X86::CALL64m_RVMARKER)
    Opc = X86::CALL64m;
  else if (MI.getOpcode() == X86::CALL64r_RVMARKER)
    Opc = X86::CALL64r;
  else if (MI.getOpcode() == X86::CALL64pcrel32_RVMARKER)
    Opc = X86::CALL64pcrel32;
  else
    llvm_unreachable("unexpected opcode");

  OriginalCall = BuildMI(MBB, MBBI, MI.getDebugLoc(), TII->get(Opc)).getInstr();
  bool RAXImplicitDead = false;
  for (MachineOperand &Op : llvm::drop_begin(MI.operands())) {
    // RAX may be 'implicit dead', if there are no other users of the return
    // value. We introduce a new use, so change it to 'implicit def'.
    if (Op.isReg() && Op.isImplicit() && Op.isDead() &&
        TRI->regsOverlap(Op.getReg(), X86::RAX)) {
      Op.setIsDead(false);
      Op.setIsDef(true);
      RAXImplicitDead = true;
    }
    OriginalCall->addOperand(Op);
  }

  // Emit marker "movq %rax, %rdi".  %rdi is not callee-saved, so it cannot be
  // live across the earlier call. The call to the ObjC runtime function returns
  // the first argument, so the value of %rax is unchanged after the ObjC
  // runtime call. On Windows targets, the runtime call follows the regular
  // x64 calling convention and expects the first argument in %rcx.
  auto TargetReg = STI->getTargetTriple().isOSWindows() ? X86::RCX : X86::RDI;
  auto *Marker = BuildMI(MBB, MBBI, MI.getDebugLoc(), TII->get(X86::MOV64rr))
                     .addReg(TargetReg, RegState::Define)
                     .addReg(X86::RAX)
                     .getInstr();
  if (MI.shouldUpdateAdditionalCallInfo())
    MBB.getParent()->moveAdditionalCallInfo(&MI, Marker);

  // Emit call to ObjC runtime.
  const uint32_t *RegMask =
      TRI->getCallPreservedMask(*MBB.getParent(), CallingConv::C);
  MachineInstr *RtCall =
      BuildMI(MBB, MBBI, MI.getDebugLoc(), TII->get(X86::CALL64pcrel32))
          .addGlobalAddress(MI.getOperand(0).getGlobal(), 0, 0)
          .addRegMask(RegMask)
          .addReg(X86::RAX,
                  RegState::Implicit |
                      (RAXImplicitDead ? (RegState::Dead | RegState::Define)
                                       : RegState::Define))
          .getInstr();
  MI.eraseFromParent();

  auto &TM = MBB.getParent()->getTarget();
  // On Darwin platforms, wrap the expanded sequence in a bundle to prevent
  // later optimizations from breaking up the sequence.
  if (TM.getTargetTriple().isOSDarwin())
    finalizeBundle(MBB, OriginalCall->getIterator(),
                   std::next(RtCall->getIterator()));
}

/// Scan backward from \p From in \p MBB looking for the most recent
/// instruction that defines physical register \p Reg via MOV16rm.
/// Returns nullptr if not found or if Reg is clobbered in between.
static MachineInstr *findDefiningMOV16rm(MachineBasicBlock &MBB,
                                         MachineBasicBlock::iterator From,
                                         Register Reg,
                                         const X86RegisterInfo *TRI) {
  for (auto It = From; It != MBB.begin();) {
    --It;
    MachineInstr &MI = *It;
    // If this instruction defines Reg via MOV16rm, we found it.
    if (MI.getOpcode() == X86::MOV16rm && MI.getOperand(0).getReg() == Reg)
      return &MI;
    // If this instruction clobbers Reg (defines it via something else, or
    // has it as an implicit def), stop searching.
    if (MI.modifiesRegister(Reg, TRI))
      return nullptr;
  }
  return nullptr;
}

/// Return true when ES still contains the value in Seg. Calls and inline
/// assembly are checked through their register masks, and any redefinition of
/// the source register invalidates the cached value.
static bool mayModifyES(const MachineInstr &MI,
                        const X86RegisterInfo *TRI) {
  switch (MI.getOpcode()) {
  case X86::INT:
  case X86::INT3:
  case X86::INTO:
    // A software interrupt handler may change segment registers even though
    // the INT instruction itself has no explicit ES def in the machine model.
    return true;
  default:
    return MI.modifiesRegister(X86::ES, TRI);
  }
}

static bool isESLoadedFrom(MachineBasicBlock &MBB,
                           MachineBasicBlock::iterator From, Register Seg,
                           const X86RegisterInfo *TRI) {
  bool SegmentModified = false;
  for (auto It = From; It != MBB.begin();) {
    --It;
    MachineInstr &MI = *It;
    if (mayModifyES(MI, TRI)) {
      return MI.getOpcode() == X86::MOV16sr &&
             MI.getOperand(0).getReg() == X86::ES &&
             MI.getOperand(1).getReg() == Seg && !SegmentModified;
    }
    SegmentModified |= MI.modifiesRegister(Seg, TRI);
  }
  return false;
}

/// Check if two MOV16rm instructions load from adjacent memory locations
/// (OffMI from [base+disp] and SegMI from [base+disp+2]), forming a
/// far pointer load pattern suitable for LES/LDS.
/// Returns true if the pattern matches.
static bool isAdjacentFarPtrLoad(MachineInstr *OffMI, MachineInstr *SegMI,
                                 MachineInstr &Use,
                                 const X86RegisterInfo *TRI) {
  if (!OffMI || !SegMI)
    return false;
  // LES replaces the segment GPR definition with an ES definition. The GPR
  // must die here (wide accesses can reuse it for a second far load/store).
  // Keep the loads adjacent to the use so folding cannot move memory reads
  // across stores or erase definitions used by intervening instructions.
  if (!Use.killsRegister(SegMI->getOperand(0).getReg(), TRI) ||
      OffMI->getNextNode() != SegMI || SegMI->getNextNode() != &Use ||
      OffMI->hasOrderedMemoryRef() || SegMI->hasOrderedMemoryRef())
    return false;
  for (unsigned Op : {1u, 3u, 5u})
    if (Register Reg = SegMI->getOperand(Op).getReg();
        Reg && OffMI->modifiesRegister(Reg, TRI))
      return false;
  // MOV16rm operands: 0=dst, 1=base, 2=scale, 3=index, 4=disp, 5=segment
  // Check that both use the same base register.
  Register OffBase = OffMI->getOperand(1).getReg();
  Register SegBase = SegMI->getOperand(1).getReg();
  if (OffBase != SegBase)
    return false;
  // Check same scale.
  if (OffMI->getOperand(2).getImm() != SegMI->getOperand(2).getImm())
    return false;
  // Check same index register (both should be noreg for simple addressing).
  if (OffMI->getOperand(3).getReg() != SegMI->getOperand(3).getReg())
    return false;
  // Check same segment override.
  if (OffMI->getOperand(5).getReg() != SegMI->getOperand(5).getReg())
    return false;
  // Symbolic displacements cannot be compared as integers. Leave those loads
  // separate so their relocations are preserved by the regular expansion.
  const MachineOperand &OffDispOp = OffMI->getOperand(4);
  const MachineOperand &SegDispOp = SegMI->getOperand(4);
  if (!OffDispOp.isImm() || !SegDispOp.isImm())
    return false;
  int64_t OffDisp = OffDispOp.getImm();
  int64_t SegDisp = SegDispOp.getImm();
  return SegDisp == OffDisp + 2;
}

/// If \p MBBI is a pseudo instruction, this method expands
/// it to the corresponding (sequence of) actual instruction(s).
/// \returns true if \p MBBI has been expanded.
bool X86ExpandPseudoImpl::expandMI(MachineBasicBlock &MBB,
                                   MachineBasicBlock::iterator MBBI) {
  MachineInstr &MI = *MBBI;
  unsigned Opcode = MI.getOpcode();
  const DebugLoc &DL = MBBI->getDebugLoc();
#define GET_EGPR_IF_ENABLED(OPC) (STI->hasEGPR() ? OPC##_EVEX : OPC)
  switch (Opcode) {
  default:
    return false;
  case X86::TCRETURNdi:
  case X86::TCRETURNdicc:
  case X86::TCRETURNri:
  case X86::TCRETURN_WIN64ri:
  case X86::TCRETURN_HIPE32ri:
  case X86::TCRETURNmi:
  case X86::TCRETURNdi64:
  case X86::TCRETURNdi64cc:
  case X86::TCRETURNri64:
  case X86::TCRETURNri64_ImpCall:
  case X86::TCRETURNmi64:
  case X86::TCRETURN_WINmi64: {
    bool isMem = Opcode == X86::TCRETURNmi || Opcode == X86::TCRETURNmi64 ||
                 Opcode == X86::TCRETURN_WINmi64;
    MachineOperand &JumpTarget = MBBI->getOperand(0);
    MachineOperand &StackAdjust = MBBI->getOperand(isMem ? X86::AddrNumOperands
                                                         : 1);
    assert(StackAdjust.isImm() && "Expecting immediate value.");

    // Adjust stack pointer.
    int StackAdj = StackAdjust.getImm();
    int MaxTCDelta = X86FI->getTCReturnAddrDelta();
    int64_t Offset = 0;
    assert(MaxTCDelta <= 0 && "MaxTCDelta should never be positive");

    // Incoporate the retaddr area.
    Offset = StackAdj - MaxTCDelta;
    assert(Offset >= 0 && "Offset should never be negative");

    if (Opcode == X86::TCRETURNdicc || Opcode == X86::TCRETURNdi64cc) {
      assert(Offset == 0 && "Conditional tail call cannot adjust the stack.");
    }

    if (Offset) {
      // Check for possible merge with preceding ADD instruction.
      Offset = X86FL->mergeSPAdd(MBB, MBBI, Offset, true);
      X86FL->emitSPUpdate(MBB, MBBI, DL, Offset, /*InEpilogue=*/true);
    }

    // Use this predicate to set REX prefix for X86_64 targets.
    bool IsX64 = STI->isTargetWin64() || STI->isTargetUEFI64();
    // Jump to label or value in register.
    if (Opcode == X86::TCRETURNdi || Opcode == X86::TCRETURNdicc ||
        Opcode == X86::TCRETURNdi64 || Opcode == X86::TCRETURNdi64cc) {
      unsigned Op;
      switch (Opcode) {
      case X86::TCRETURNdi:
        Op = X86::TAILJMPd;
        break;
      case X86::TCRETURNdicc:
        Op = X86::TAILJMPd_CC;
        break;
      case X86::TCRETURNdi64cc:
        assert(!MBB.getParent()->hasWinCFI() &&
               "Conditional tail calls confuse "
               "the Win64 unwinder.");
        Op = X86::TAILJMPd64_CC;
        break;
      default:
        // Note: Win64 uses REX prefixes indirect jumps out of functions, but
        // not direct ones.
        Op = X86::TAILJMPd64;
        break;
      }
      MachineInstrBuilder MIB = BuildMI(MBB, MBBI, DL, TII->get(Op));
      if (JumpTarget.isGlobal()) {
        MIB.addGlobalAddress(JumpTarget.getGlobal(), JumpTarget.getOffset(),
                             JumpTarget.getTargetFlags());
      } else {
        assert(JumpTarget.isSymbol());
        MIB.addExternalSymbol(JumpTarget.getSymbolName(),
                              JumpTarget.getTargetFlags());
      }
      if (Op == X86::TAILJMPd_CC || Op == X86::TAILJMPd64_CC) {
        MIB.addImm(MBBI->getOperand(2).getImm());
      }

    } else if (Opcode == X86::TCRETURNmi || Opcode == X86::TCRETURNmi64 ||
               Opcode == X86::TCRETURN_WINmi64) {
      unsigned Op = (Opcode == X86::TCRETURNmi)
                        ? X86::TAILJMPm
                        : (IsX64 ? X86::TAILJMPm64_REX : X86::TAILJMPm64);
      MachineInstrBuilder MIB = BuildMI(MBB, MBBI, DL, TII->get(Op));
      for (unsigned i = 0; i != X86::AddrNumOperands; ++i)
        MIB.add(MBBI->getOperand(i));
    } else if (Opcode == X86::TCRETURNri64 ||
               Opcode == X86::TCRETURNri64_ImpCall ||
               Opcode == X86::TCRETURN_WIN64ri) {
      JumpTarget.setIsKill();
      BuildMI(MBB, MBBI, DL,
              TII->get(IsX64 ? X86::TAILJMPr64_REX : X86::TAILJMPr64))
          .add(JumpTarget);
    } else {
      assert(!IsX64 && "Win64 and UEFI64 require REX for indirect jumps.");
      JumpTarget.setIsKill();
      BuildMI(MBB, MBBI, DL, TII->get(X86::TAILJMPr))
          .add(JumpTarget);
    }

    MachineInstr &NewMI = *std::prev(MBBI);
    NewMI.copyImplicitOps(*MBBI->getParent()->getParent(), *MBBI);
    NewMI.setCFIType(*MBB.getParent(), MI.getCFIType());

    // Update the call info.
    if (MBBI->isCandidateForAdditionalCallInfo())
      MBB.getParent()->moveAdditionalCallInfo(&*MBBI, &NewMI);

    // Delete the pseudo instruction TCRETURN.
    MBB.erase(MBBI);

    return true;
  }
  case X86::EH_RETURN:
  case X86::EH_RETURN64: {
    MachineOperand &DestAddr = MBBI->getOperand(0);
    assert(DestAddr.isReg() && "Offset should be in register!");
    const bool Uses64BitFramePtr = STI->isTarget64BitLP64();
    Register StackPtr = TRI->getStackRegister();
    BuildMI(MBB, MBBI, DL,
            TII->get(Uses64BitFramePtr ? X86::MOV64rr : X86::MOV32rr), StackPtr)
        .addReg(DestAddr.getReg());
    if (STI->hasSHSTK()) {
      unsigned PopOpcode = STI->is64Bit() ? X86::POP64r : X86::POP32r;
      unsigned JumpOpcode = X86::JMP32r;
      if (Uses64BitFramePtr)
        JumpOpcode = STI->isTargetWin64() || STI->isTargetUEFI64()
                         ? X86::JMP64r_REX
                         : X86::JMP64r;
      BuildMI(MBB, MBBI, DL, TII->get(PopOpcode))
          .addReg(DestAddr.getReg(), RegState::Define);
      BuildMI(MBB, MBBI, DL, TII->get(JumpOpcode)).addReg(DestAddr.getReg());
      MBB.erase(MBBI);
    }
    // The EH_RETURN pseudo is really removed during the MC Lowering.
    return true;
  }
  case X86::IRET: {
    // Adjust stack to erase error code
    int64_t StackAdj = MBBI->getOperand(0).getImm();
    X86FL->emitSPUpdate(MBB, MBBI, DL, StackAdj, true);
    // Replace pseudo with machine iret
    unsigned RetOp = STI->is64Bit()  ? X86::IRET64
                     : STI->isIA16() ? X86::IRET16
                                      : X86::IRET32;
    // Use UIRET if UINTR is present (except for building kernel)
    if (STI->is64Bit() && STI->hasUINTR() &&
        MBB.getParent()->getTarget().getCodeModel() != CodeModel::Kernel)
      RetOp = X86::UIRET;
    BuildMI(MBB, MBBI, DL, TII->get(RetOp));
    MBB.erase(MBBI);
    return true;
  }
  case X86::IA16_CALL_ON_STACK: {
    if (!STI->isIA16())
      report_fatal_error("IA16 call-on-stack pseudo requires an IA16 target");

    MachineFunction &MF = *MBB.getParent();
    auto AddAddress = [](MachineInstrBuilder &MIB, Register Base, int Offset,
                         Register Segment) {
      MIB.addReg(Base)
          .addImm(1)
          .addReg(X86::NoRegister)
          .addImm(Offset)
          .addReg(Segment);
    };
    auto AddVolatileMemory = [&](MachineInstrBuilder &MIB,
                                 MachineMemOperand::Flags Flags,
                                 unsigned Size = 2) {
      MIB.addMemOperand(MF.getMachineMemOperand(
          MachinePointerInfo(), Flags | MachineMemOperand::MOVolatile, Size,
          Align(1)));
    };
    auto LoadWord = [&](Register Base, int Offset, Register Segment,
                        Register Dst) {
      MachineInstrBuilder Load =
          BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16rm), Dst);
      AddAddress(Load, Base, Offset, Segment);
      AddVolatileMemory(Load, MachineMemOperand::MOLoad);
    };
    auto PushWord = [&](Register Base, int Offset, Register Segment) {
      MachineInstrBuilder Push =
          BuildMI(MBB, MBBI, DL, TII->get(X86::PUSH16rmm));
      AddAddress(Push, Base, Offset, Segment);
      AddVolatileMemory(Push, MachineMemOperand::MOLoad);
    };
    auto MovRR = [&](Register Dst, Register Src) {
      BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16rr), Dst).addReg(Src);
    };
    auto Unary = [&](unsigned Opc, Register Reg) {
      BuildMI(MBB, MBBI, DL, TII->get(Opc), Reg).addReg(Reg);
    };
    auto Binary = [&](unsigned Opc, Register Dst, Register LHS,
                      Register RHS) {
      BuildMI(MBB, MBBI, DL, TII->get(Opc), Dst).addReg(LHS).addReg(RHS);
    };
    auto ClearInterrupts = [&]() {
      BuildMI(MBB, MBBI, DL, TII->get(X86::CLI));
    };

    // Save the caller's flags and transition registers on its current stack.
    MachineInstr *PushFlags =
        BuildMI(MBB, MBBI, DL, TII->get(X86::PUSHF16)).getInstr();
    // The bridge snapshots physical FLAGS state that LLVM does not model as
    // an ordinary C input. Permit the implicit uses without requiring
    // EFLAGS and DF to be live-in values in this block.
    assert(PushFlags->getOperand(2).getReg() == X86::EFLAGS &&
           "Unexpected PUSHF16 register operand; expected EFLAGS");
    PushFlags->getOperand(2).setIsUndef();
    assert(PushFlags->getOperand(3).getReg() == X86::DF &&
           "Unexpected PUSHF16 register operand; expected DF");
    PushFlags->getOperand(3).setIsUndef();
    ClearInterrupts();
    BuildMI(MBB, MBBI, DL, TII->get(X86::PUSH16r)).addReg(X86::SI);
    // Preserve DI's physical value without requiring it to be a compiler
    // live-in; the public call-on-stack operation does not expose DI as an
    // input.
    BuildMI(MBB, MBBI, DL, TII->get(X86::PUSH16r))
        .addReg(X86::DI, RegState::Undef);
    BuildMI(MBB, MBBI, DL, TII->get(X86::PUSHES16));
    for (unsigned Offset = 0; Offset != 10; Offset += 2)
      PushWord(X86::SI, Offset, X86::SS);

    BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16rs), X86::SI).addReg(X86::SS);
    MovRR(X86::DI, X86::SP);
    BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16sr), X86::ES).addReg(X86::SI);
    LoadWord(X86::DI, 8, X86::ES, X86::DX);  // Target segment.
    LoadWord(X86::DI, 6, X86::ES, X86::CX);  // Stack top.

    // Select the current stack only when SS matches and its original SP lies
    // within [bottom, top). A mask-based select keeps this pseudo local to one
    // machine block and uses only 8086 instructions.
    MovRR(X86::BX, X86::DX);
    Binary(X86::XOR16rr, X86::BX, X86::BX, X86::SI);
    Unary(X86::NEG16r, X86::BX);
    Binary(X86::SBB16rr, X86::BX, X86::BX, X86::BX);
    Unary(X86::NOT16r, X86::BX);  // FFFF only when the segments match.

    MovRR(X86::DX, X86::DI);
    BuildMI(MBB, MBBI, DL, TII->get(X86::ADD16ri8), X86::DX)
        .addReg(X86::DX)
        .addImm(18);
    MachineInstrBuilder LowerBound =
        BuildMI(MBB, MBBI, DL, TII->get(X86::CMP16rm));
    LowerBound.addReg(X86::DX);
    AddAddress(LowerBound, X86::DI, 4, X86::ES);
    AddVolatileMemory(LowerBound, MachineMemOperand::MOLoad);
    Binary(X86::SBB16rr, X86::DX, X86::DX, X86::DX);
    Unary(X86::NOT16r, X86::DX);  // FFFF when original SP >= bottom.
    Binary(X86::AND16rr, X86::BX, X86::BX, X86::DX);

    MovRR(X86::DX, X86::DI);
    BuildMI(MBB, MBBI, DL, TII->get(X86::ADD16ri8), X86::DX)
        .addReg(X86::DX)
        .addImm(18);
    BuildMI(MBB, MBBI, DL, TII->get(X86::CMP16rr))
        .addReg(X86::DX)
        .addReg(X86::CX);
    Binary(X86::SBB16rr, X86::DX, X86::DX, X86::DX);
    Binary(X86::AND16rr, X86::BX, X86::BX, X86::DX);

    MovRR(X86::DX, X86::DI);
    Binary(X86::AND16rr, X86::DX, X86::DX, X86::BX);
    Unary(X86::NOT16r, X86::BX);
    Binary(X86::AND16rr, X86::BX, X86::BX, X86::CX);
    Binary(X86::OR16rr, X86::DX, X86::DX, X86::BX);

    LoadWord(X86::DI, 8, X86::ES, X86::CX);  // Target segment.
    BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16sr), X86::SS).addReg(X86::CX);
    MovRR(X86::SP, X86::DX);

    // The callback sees the saved caller FLAGS and a clear DF. Its far return
    // leaves the temporary stack pointer below the transition record.
    BuildMI(MBB, MBBI, DL, TII->get(X86::PUSH16r)).addReg(X86::SI);
    BuildMI(MBB, MBBI, DL, TII->get(X86::PUSH16r)).addReg(X86::DI);
    PushWord(X86::DI, 2, X86::ES);
    PushWord(X86::DI, 0, X86::ES);
    MovRR(X86::SI, X86::SP);
    PushWord(X86::DI, 16, X86::ES);
    BuildMI(MBB, MBBI, DL, TII->get(X86::POPF16));
    BuildMI(MBB, MBBI, DL, TII->get(X86::CLD));
    MachineInstrBuilder FarCall =
        BuildMI(MBB, MBBI, DL, TII->get(X86::FARCALL16m));
    AddAddress(FarCall, X86::SI, 0, X86::SS);
    AddVolatileMemory(FarCall, MachineMemOperand::MOLoad, 4);

    ClearInterrupts();
    BuildMI(MBB, MBBI, DL, TII->get(X86::ADD16ri8), X86::SP)
        .addReg(X86::SP)
        .addImm(4);
    BuildMI(MBB, MBBI, DL, TII->get(X86::POP16r), X86::DI);
    BuildMI(MBB, MBBI, DL, TII->get(X86::POP16r), X86::SI);
    BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16sr), X86::SS).addReg(X86::SI);
    MovRR(X86::SP, X86::DI);
    BuildMI(MBB, MBBI, DL, TII->get(X86::ADD16ri8), X86::SP)
        .addReg(X86::SP)
        .addImm(10);
    BuildMI(MBB, MBBI, DL, TII->get(X86::POPES16));
    BuildMI(MBB, MBBI, DL, TII->get(X86::POP16r), X86::DI);
    BuildMI(MBB, MBBI, DL, TII->get(X86::POP16r), X86::SI);
    BuildMI(MBB, MBBI, DL, TII->get(X86::POPF16));

    MBB.erase(MBBI);
    return true;
  }
  case X86::IA16_PRIVATE_INTR_ENTRY:
  case X86::IA16_PRIVATE_INTR_FRAME_COPY:
  case X86::IA16_PRIVATE_INTR_EXIT:
  case X86::IA16_PRIVATE_INTR_TAILCHAIN: {
    const bool IsTailchain = Opcode == X86::IA16_PRIVATE_INTR_TAILCHAIN;
    if (IsTailchain &&
        isIA16OrdinaryIretTailchain(MBB.getParent()->getFunction())) {
      if (!STI->isIA16() || MBBI->getNumExplicitOperands() < 2 ||
          !MBBI->getOperand(0).isReg() || !MBBI->getOperand(1).isReg())
        report_fatal_error("malformed IA16 ordinary tailchain target");

      MachineFunction &MF = *MBB.getParent();
      const Register TargetOffset = MBBI->getOperand(0).getReg();
      const Register TargetSegment = MBBI->getOperand(1).getReg();
      // X86ISelLowering pins these to AX and DX.  This lets the tail sequence
      // save old DI and BP without destroying either target word.
      if (TargetOffset != X86::AX || TargetSegment != X86::DX)
        report_fatal_error("IA16 ordinary tailchain lost its fixed target registers");
      auto AddFrameAddress = [&](MachineInstrBuilder &MIB, int64_t Offset) {
        MIB.addReg(X86::BP)
            .addImm(1)
            .addReg(X86::NoRegister)
            .addImm(Offset)
            .addReg(X86::SS);
      };
      auto AddVolatileWord = [&](MachineInstrBuilder &MIB,
                                 MachineMemOperand::Flags Flags) {
        MIB.addMemOperand(MF.getMachineMemOperand(
            MachinePointerInfo(), Flags | MachineMemOperand::MOVolatile, 2,
            Align(1)));
      };
      auto LoadFrameWord = [&](int64_t Offset, Register Dst) {
        MachineInstrBuilder Load =
            BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16rm), Dst);
        AddFrameAddress(Load, Offset);
        AddVolatileWord(Load, MachineMemOperand::MOLoad);
      };
      auto StoreFrameWord = [&](int64_t Offset, Register Src) {
        MachineInstrBuilder Store =
            BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16mr));
        AddFrameAddress(Store, Offset);
        Store.addReg(Src, RegState::Kill);
        AddVolatileWord(Store, MachineMemOperand::MOStore);
      };

      // Preserve incoming DI before its save slot becomes the target offset.
      // Then preserve old BP in AX, stage target CS over the old BP slot, and
      // move SP to the remaining register image before replacing BP. The
      // following seven pops restore ES, DS, AX, CX, DX, BX, and SI. LRET
      // consumes only the staged pointer and leaves SP at the untouched
      // hardware IRET frame.
      LoadFrameWord(-2, X86::DI);
      StoreFrameWord(-2, TargetOffset);
      LoadFrameWord(0, X86::AX);
      StoreFrameWord(0, TargetSegment);
      LoadFrameWord(-18, X86::SI);
      BuildMI(MBB, MBBI, DL, TII->get(X86::AND16ri), X86::SI)
          .addReg(X86::SI)
          .addImm(0xfcff);
      BuildMI(MBB, MBBI, DL, TII->get(X86::PUSH16r)).addReg(X86::SI);
      BuildMI(MBB, MBBI, DL, TII->get(X86::POPF16));
      BuildMI(MBB, MBBI, DL, TII->get(X86::LEA16r), X86::SP)
          .addReg(X86::BP)
          .addImm(1)
          .addReg(X86::NoRegister)
          .addImm(-16)
          .addReg(X86::NoRegister);
      BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16rr), X86::BP)
          .addReg(X86::AX);
      BuildMI(MBB, MBBI, DL, TII->get(X86::POPES16));
      BuildMI(MBB, MBBI, DL, TII->get(X86::POPDS16));
      for (Register Reg : {X86::AX, X86::CX, X86::DX, X86::BX, X86::SI})
        BuildMI(MBB, MBBI, DL, TII->get(X86::POP16r), Reg);
      BuildMI(MBB, MBBI, DL, TII->get(X86::LRET16));
      MBB.erase(MBBI);
      return true;
    }

    // The operands are the validated linker declarations in the order
    // bottom, top, scratch, except the terminal tailchain, which prefixes
    // the two already-materialized target words. Keep them as GlobalValues
    // until expansion so each CS-relative field can carry an ordinary
    // near-symbol addend.
    const bool IsCallback = isIA16FarCallback(MBB.getParent()->getFunction());
    const unsigned SymbolBase = IsTailchain ? 2 : 0;
    const unsigned RequiredOperands = IsTailchain ? 5 : 3;
    if (MBBI->getNumExplicitOperands() < RequiredOperands)
      report_fatal_error(
          "malformed IA16 private interrupt pseudo: missing linker symbols");
    if (IsTailchain &&
        (!MBBI->getOperand(0).isReg() || !MBBI->getOperand(1).isReg() ||
         !MBBI->getOperand(0).getReg().isValid() ||
         !MBBI->getOperand(1).getReg().isValid()))
      report_fatal_error(
          "malformed IA16 private tailchain pseudo: target words are not "
          "registers");
    const MachineOperand &StackBottom = MBBI->getOperand(SymbolBase);
    const MachineOperand &StackTop = MBBI->getOperand(SymbolBase + 1);
    const MachineOperand &Scratch = MBBI->getOperand(SymbolBase + 2);
    for (const MachineOperand *Symbol : {&StackBottom, &StackTop, &Scratch})
      if (!Symbol->isGlobal() && !Symbol->isSymbol())
        report_fatal_error(
            "malformed IA16 private interrupt pseudo: linker operand is not "
            "a symbol");
    MachineFunction &MF = *MBB.getParent();
    Attribute SegmentAttr =
        MF.getFunction().getFnAttribute("ia16-private-stack-segment");
    const bool HasSelectedSegment = SegmentAttr.isValid();
    const Register OwnedScratchSegment =
        HasSelectedSegment ? X86::SS : X86::CS;

    auto AddLinkerOperand = [&](MachineInstrBuilder &MIB,
                                const MachineOperand &Symbol,
                                int64_t Addend) {
      if (Symbol.isGlobal()) {
        MIB.addGlobalAddress(Symbol.getGlobal(), Symbol.getOffset() + Addend,
                             X86II::MO_NO_FLAG);
        return;
      }
      if (!Symbol.isSymbol())
        report_fatal_error(
            "malformed IA16 private interrupt pseudo: linker operand is not "
            "a symbol");
      MIB.addExternalSymbol(Symbol.getSymbolName(), X86II::MO_NO_FLAG);
      // MachineOperand::CreateES initializes offsets to zero, but the MC
      // lowering accepts an offset on an external symbol as well.  This keeps
      // top-6 valid when frontend IR carries only the validated symbol name.
      if (Addend) {
        // BuildMI may already contain implicit operands and the instruction
        // may still be missing later explicit operands, so neither the last
        // operand nor getNumExplicitOperands() identifies the one just added.
        for (unsigned I = MIB->getNumOperands(); I != 0; --I) {
          MachineOperand &MO = MIB->getOperand(I - 1);
          if (MO.isSymbol()) {
            MO.setOffset(Addend);
            return;
          }
        }
        llvm_unreachable("missing IA16 private stack external symbol");
      }
    };

    auto AddDirectAddress = [&](MachineInstrBuilder &MIB,
                                const MachineOperand &Symbol, int64_t Addend,
                                Register Segment) {
      MIB.addReg(X86::NoRegister).addImm(1).addReg(X86::NoRegister);
      AddLinkerOperand(MIB, Symbol, Addend);
      MIB.addReg(Segment);
    };

    auto AddRegisterAddress = [&](MachineInstrBuilder &MIB, Register Base,
                                  int64_t Addend, Register Segment) {
      MIB.addReg(Base).addImm(1).addReg(X86::NoRegister);
      MIB.addImm(Addend).addReg(Segment);
    };

    auto AddVolatileMemory = [&](MachineInstrBuilder &MIB, MachineMemOperand::Flags Flags,
                                 unsigned Size = 2) {
      MIB.addMemOperand(MF.getMachineMemOperand(
          MachinePointerInfo(), Flags | MachineMemOperand::MOVolatile,
          Size, Align(1)));
    };

    auto LoadDirectWord = [&](const MachineOperand &Symbol, int64_t Addend,
                              Register Segment, Register Dst) {
      MachineInstrBuilder Load =
          BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16rm), Dst);
      AddDirectAddress(Load, Symbol, Addend, Segment);
      AddVolatileMemory(Load, MachineMemOperand::MOLoad);
    };

    auto StoreDirectWord = [&](const MachineOperand &Symbol, int64_t Addend,
                               Register Segment, Register Src) {
      MachineInstrBuilder Store =
          BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16mr));
      AddDirectAddress(Store, Symbol, Addend, Segment);
      Store.addReg(Src);
      AddVolatileMemory(Store, MachineMemOperand::MOStore);
    };

    auto LoadRegisterWord = [&](Register Base, int64_t Addend,
                                Register Segment, Register Dst) {
      MachineInstrBuilder Load =
          BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16rm), Dst);
      AddRegisterAddress(Load, Base, Addend, Segment);
      AddVolatileMemory(Load, MachineMemOperand::MOLoad);
    };

    auto StoreRegisterWord = [&](Register Base, int64_t Addend,
                                 Register Segment, Register Src) {
      MachineInstrBuilder Store =
          BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16mr));
      AddRegisterAddress(Store, Base, Addend, Segment);
      Store.addReg(Src);
      AddVolatileMemory(Store, MachineMemOperand::MOStore);
    };

    if (Opcode == X86::IA16_PRIVATE_INTR_FRAME_COPY) {
      // The ordinary X86_INTR prologue has already saved the incoming ES,
      // AX, and SI values in the fixed BP frame.  Preserve the live segment
      // values while ES temporarily names the interrupted stack, then
      // restore every temporary before the first body instruction.
      LoadDirectWord(Scratch, 0, OwnedScratchSegment, X86::AX);
      BuildMI(MBB, MBBI, DL, TII->get(X86::PUSHDS16));
      BuildMI(MBB, MBBI, DL, TII->get(X86::PUSHES16));
      BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16sr), X86::ES)
          .addReg(X86::AX);
      LoadDirectWord(Scratch, 2, OwnedScratchSegment, X86::SI);

      // Use explicit 16-bit displacements for all three words.  The 8086
      // effective-address addition then wraps each word independently at
      // FFFF, including an odd or boundary-crossing incoming SP.
      for (unsigned Offset = 0; Offset != (IsCallback ? 4u : 6u); Offset += 2) {
        LoadRegisterWord(X86::SI, Offset, X86::ES, X86::AX);
        MachineInstrBuilder Store =
            BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16mr));
        AddRegisterAddress(Store, X86::BP, 2 + Offset, X86::SS);
        Store.addReg(X86::AX);
        AddVolatileMemory(Store, MachineMemOperand::MOStore);
      }

      BuildMI(MBB, MBBI, DL, TII->get(X86::POPES16));
      BuildMI(MBB, MBBI, DL, TII->get(X86::POPDS16));
      LoadRegisterWord(X86::BP, -12, X86::SS, X86::AX);
      LoadRegisterWord(X86::BP, -4, X86::SS, X86::SI);
      if (IsCallback) {
        MachineInstrBuilder PushFlags =
            BuildMI(MBB, MBBI, DL, TII->get(X86::PUSH16rmm));
        AddDirectAddress(PushFlags, Scratch, 10, OwnedScratchSegment);
        AddVolatileMemory(PushFlags, MachineMemOperand::MOLoad);
        BuildMI(MBB, MBBI, DL, TII->get(X86::POPF16));
      }
      MBB.erase(MBBI);
      return true;
    }

    if (Opcode == X86::IA16_PRIVATE_INTR_ENTRY) {
      // Scratch is transition-only. Mask interrupts before touching it so
      // an interrupt-enabled caller cannot race a nested entry.
      BuildMI(MBB, MBBI, DL, TII->get(X86::PUSHF16));
      BuildMI(MBB, MBBI, DL, TII->get(X86::CLI));
      Register EntryScratchSegment = X86::CS;
      if (HasSelectedSegment) {
        // Preserve the incoming values on the foreign stack before using ES
        // to address transition scratch in the selected segment.
        BuildMI(MBB, MBBI, DL, TII->get(X86::PUSH16r)).addReg(X86::AX);
        BuildMI(MBB, MBBI, DL, TII->get(X86::PUSH16r)).addReg(X86::BX);
        BuildMI(MBB, MBBI, DL, TII->get(X86::PUSHES16));
        BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16ri), X86::AX)
            .addExternalSymbol(MF.createExternalSymbolName(
                                   SegmentAttr.getValueAsString()),
                               X86II::MO_IA16_SEGMENT);
        BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16sr), X86::ES)
            .addReg(X86::AX);
        EntryScratchSegment = X86::ES;
        for (unsigned Offset : {8u, 6u, 4u, 10u}) {
          BuildMI(MBB, MBBI, DL, TII->get(X86::POP16r), X86::AX);
          StoreDirectWord(Scratch, Offset, EntryScratchSegment, X86::AX);
        }
      } else {
        StoreDirectWord(Scratch, 4, X86::CS, X86::AX);
        StoreDirectWord(Scratch, 6, X86::CS, X86::BX);
        BuildMI(MBB, MBBI, DL, TII->get(X86::POP16r), X86::AX);
        StoreDirectWord(Scratch, 10, X86::CS, X86::AX);
      }
      BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16rr), X86::AX)
          .addReg(X86::SP);
      StoreDirectWord(Scratch, 2, EntryScratchSegment, X86::AX);
      BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16rs), X86::AX)
          .addReg(X86::SS);
      StoreDirectWord(Scratch, 0, EntryScratchSegment, X86::AX);

      // Compute a mask for SS == the owned segment and bottom <= SP < top.
      // If it is set,
      // grow from the current stack rather than resetting a live frame.
      BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16rs), X86::BX)
          .addReg(HasSelectedSegment ? X86::ES : X86::CS);
      BuildMI(MBB, MBBI, DL, TII->get(X86::XOR16rr), X86::AX)
          .addReg(X86::AX).addReg(X86::BX);
      BuildMI(MBB, MBBI, DL, TII->get(X86::NEG16r), X86::AX)
          .addReg(X86::AX);
      BuildMI(MBB, MBBI, DL, TII->get(X86::SBB16rr), X86::AX)
          .addReg(X86::AX).addReg(X86::AX);
      BuildMI(MBB, MBBI, DL, TII->get(X86::NOT16r), X86::AX)
          .addReg(X86::AX);
      LoadDirectWord(Scratch, 2, EntryScratchSegment, X86::BX);
      MachineInstrBuilder CompareBottom =
          BuildMI(MBB, MBBI, DL, TII->get(X86::CMP16ri)).addReg(X86::BX);
      AddLinkerOperand(CompareBottom, StackBottom, 0);
      BuildMI(MBB, MBBI, DL, TII->get(X86::SBB16rr), X86::BX)
          .addReg(X86::BX).addReg(X86::BX);
      BuildMI(MBB, MBBI, DL, TII->get(X86::NOT16r), X86::BX)
          .addReg(X86::BX);
      BuildMI(MBB, MBBI, DL, TII->get(X86::AND16rr), X86::AX)
          .addReg(X86::AX).addReg(X86::BX);
      LoadDirectWord(Scratch, 2, EntryScratchSegment, X86::BX);
      MachineInstrBuilder CompareTop =
          BuildMI(MBB, MBBI, DL, TII->get(X86::CMP16ri)).addReg(X86::BX);
      AddLinkerOperand(CompareTop, StackTop, 0);
      BuildMI(MBB, MBBI, DL, TII->get(X86::SBB16rr), X86::BX)
          .addReg(X86::BX).addReg(X86::BX);
      BuildMI(MBB, MBBI, DL, TII->get(X86::AND16rr), X86::AX)
          .addReg(X86::AX).addReg(X86::BX);
      LoadDirectWord(Scratch, 2, EntryScratchSegment, X86::BX);
      MachineInstrBuilder XorTop =
          BuildMI(MBB, MBBI, DL, TII->get(X86::XOR16ri), X86::BX)
              .addReg(X86::BX);
      AddLinkerOperand(XorTop, StackTop, 0);
      BuildMI(MBB, MBBI, DL, TII->get(X86::AND16rr), X86::BX)
          .addReg(X86::BX).addReg(X86::AX);
      MachineInstrBuilder SelectTop =
          BuildMI(MBB, MBBI, DL, TII->get(X86::XOR16ri), X86::BX)
              .addReg(X86::BX);
      AddLinkerOperand(SelectTop, StackTop, 0);
      // Six bytes for the synthetic hardware frame, followed by the
      // per-invocation old SS, old SP, and live entry FLAGS.
      BuildMI(MBB, MBBI, DL, TII->get(X86::SUB16ri), X86::BX)
          .addReg(X86::BX).addImm(12);
      BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16rs), X86::AX)
          .addReg(HasSelectedSegment ? X86::ES : X86::CS);
      BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16sr), X86::SS)
          .addReg(X86::AX);
      BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16rr), X86::SP)
          .addReg(X86::BX);
      for (unsigned Offset = 0; Offset != 6; Offset += 2) {
        LoadDirectWord(Scratch, Offset == 4 ? 10 : Offset,
                       OwnedScratchSegment, X86::AX);
        StoreRegisterWord(X86::BX, 6 + Offset, X86::SS, X86::AX);
      }
      if (HasSelectedSegment) {
        LoadDirectWord(Scratch, 8, OwnedScratchSegment, X86::AX);
        BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16sr), X86::ES)
            .addReg(X86::AX);
      }
      LoadDirectWord(Scratch, 4, OwnedScratchSegment, X86::AX);
      LoadDirectWord(Scratch, 6, OwnedScratchSegment, X86::BX);
      MBB.erase(MBBI);
      return true;
    }

    // Keep scratch and the old-stack copy exclusive to this invocation.
    BuildMI(MBB, MBBI, DL, TII->get(X86::CLI));

    if (IsCallback) {
      LoadRegisterWord(X86::BP, 12, X86::SS, X86::AX);
      // Preserve incoming IF and the other entry flags, while retaining the
      // callback ABI guarantee that DF is clear on return.
      BuildMI(MBB, MBBI, DL, TII->get(X86::AND16ri), X86::AX)
          .addReg(X86::AX).addImm(0xfbff);
      StoreDirectWord(Scratch, 10, OwnedScratchSegment, X86::AX);
    }

    if (IsTailchain) {
      // The lowering pins the packed words in AX and DX, but use the explicit
      // operands here rather than assuming that implementation detail.  Both
      // values are staged before AX/DX become frame-copy temporaries, so the
      // expression represented by the intrinsic is consumed exactly once.
      const Register TargetOffset = MBBI->getOperand(0).getReg();
      const Register TargetSegment = MBBI->getOperand(1).getReg();
      StoreDirectWord(Scratch, 6, OwnedScratchSegment, TargetOffset);
      StoreDirectWord(Scratch, 8, OwnedScratchSegment, TargetSegment);
      LoadRegisterWord(X86::BP, 12, X86::SS, X86::AX);
      StoreDirectWord(Scratch, 10, OwnedScratchSegment, X86::AX);
    }

    // The compiler's private frame has the established order
    // ES, DS, AX, CX, DX, BX, SI, DI, BP, IP, CS, FLAGS at BP-16.
    // Copy it to the documented old-stack save area before changing SS.
    LoadRegisterWord(X86::BP, 8, X86::SS, X86::DX);
    LoadRegisterWord(X86::BP, 10, X86::SS, X86::BX);
    BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16sr), X86::ES)
        .addReg(X86::DX);
    BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16rr), X86::DI)
        .addReg(X86::BX);
    unsigned ExtraExitBytes =
        HasSelectedSegment ? (IsTailchain ? 4 : IsCallback ? 2 : 0) : 0;
    BuildMI(MBB, MBBI, DL, TII->get(X86::SUB16ri), X86::DI)
        .addReg(X86::DI)
        .addImm(18 + ExtraExitBytes);
    BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16rr), X86::SI)
        .addReg(X86::BP);
    BuildMI(MBB, MBBI, DL, TII->get(X86::SUB16ri), X86::SI)
        .addReg(X86::SI)
        .addImm(16);
    for (int Offset = IsCallback ? 20 : 22; Offset >= 0; Offset -= 2) {
      LoadRegisterWord(X86::SI, Offset, X86::SS, X86::AX);
      StoreRegisterWord(X86::DI, Offset + (Offset >= 18 ? ExtraExitBytes : 0),
                        X86::ES, X86::AX);
    }
    if (HasSelectedSegment && IsTailchain) {
      LoadDirectWord(Scratch, 6, OwnedScratchSegment, X86::AX);
      StoreRegisterWord(X86::DI, 18, X86::ES, X86::AX);
      LoadDirectWord(Scratch, 8, OwnedScratchSegment, X86::AX);
      StoreRegisterWord(X86::DI, 20, X86::ES, X86::AX);
    } else if (HasSelectedSegment && IsCallback) {
      LoadDirectWord(Scratch, 10, OwnedScratchSegment, X86::AX);
      StoreRegisterWord(X86::DI, 18, X86::ES, X86::AX);
    }
    if (IsTailchain) {
      // Reinstall the flags captured at hardware entry. The old target is a
      // true interrupt tail destination, so it must observe the entry
      // arithmetic flags and DF while IF and TF remain disabled during
      // dispatch. The eventual IRET path instead consumes the edited flags
      // copied from the synthetic hardware frame above.
      LoadDirectWord(Scratch, 10, OwnedScratchSegment, X86::AX);
      BuildMI(MBB, MBBI, DL, TII->get(X86::AND16ri), X86::AX)
          .addReg(X86::AX)
          .addImm(0xfcff);
      BuildMI(MBB, MBBI, DL, TII->get(X86::PUSH16r)).addReg(X86::AX);
      BuildMI(MBB, MBBI, DL, TII->get(X86::POPF16));
    }
    BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16sr), X86::SS)
        .addReg(X86::DX);
    BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16rr), X86::SP)
        .addReg(X86::DI);
    BuildMI(MBB, MBBI, DL, TII->get(X86::POPES16));
    BuildMI(MBB, MBBI, DL, TII->get(X86::POPDS16));
    for (Register Reg : {X86::AX, X86::CX, X86::DX, X86::BX, X86::SI,
                         X86::DI, X86::BP})
      BuildMI(MBB, MBBI, DL, TII->get(X86::POP16r), Reg);
    if (IsTailchain && HasSelectedSegment) {
      BuildMI(MBB, MBBI, DL, TII->get(X86::LRET16));
    } else if (IsTailchain) {
      MachineInstrBuilder Jump =
          BuildMI(MBB, MBBI, DL, TII->get(X86::FARJMP16m));
      AddDirectAddress(Jump, Scratch, 6, X86::CS);
      AddVolatileMemory(Jump, MachineMemOperand::MOLoad, /*Size=*/4);
    } else if (IsCallback) {
      if (!HasSelectedSegment) {
        MachineInstrBuilder PushFlags =
            BuildMI(MBB, MBBI, DL, TII->get(X86::PUSH16rmm));
        AddDirectAddress(PushFlags, Scratch, 10, X86::CS);
        AddVolatileMemory(PushFlags, MachineMemOperand::MOLoad);
      }
      BuildMI(MBB, MBBI, DL, TII->get(X86::POPF16));
      BuildMI(MBB, MBBI, DL, TII->get(X86::LRET16));
    } else {
      BuildMI(MBB, MBBI, DL, TII->get(X86::IRET16));
    }
    MBB.erase(MBBI);
    return true;
  }
  case X86::IA16_INTR_SERVICE32_ENTRY:
  case X86::IA16_INTR_SERVICE32_EXIT: {
    const bool IsEntry = Opcode == X86::IA16_INTR_SERVICE32_ENTRY;
    // AX and BX are borrowed for the entry copy, while SI/DI/BP must retain
    // their full caller values across the service call.  CX and DX remain
    // untouched until their initial dwords are written to the public state.
    const unsigned NumFrameSlots = 5;
    const unsigned OpsPerFrameSlot = 5;
    const MachineInstr::MIFlag BridgeFlag =
        IsEntry ? MachineInstr::FrameSetup : MachineInstr::FrameDestroy;
    if (!STI->isIA16() || !STI->hasISA386() ||
        MBBI->getNumExplicitOperands() != NumFrameSlots * OpsPerFrameSlot)
      report_fatal_error("malformed IA16 interrupt service pseudo");

    // Each fixed scratch address is a resolved BP-relative SS tuple emitted
    // by frame lowering.  Do not use DS defaults: callers may enter with
    // unrelated DS and SS values.
    struct FrameAddress {
      Register Base;
      int64_t Scale;
      Register Index;
      int64_t Displacement;
      Register Segment;
    };
    SmallVector<FrameAddress, NumFrameSlots> FrameSlots;
    for (unsigned I = 0; I != NumFrameSlots; ++I) {
      unsigned BaseOp = I * OpsPerFrameSlot;
      if (!MBBI->getOperand(BaseOp).isReg() ||
          MBBI->getOperand(BaseOp).getReg() != X86::BP ||
          !MBBI->getOperand(BaseOp + 1).isImm() ||
          MBBI->getOperand(BaseOp + 1).getImm() != 1 ||
          !MBBI->getOperand(BaseOp + 2).isReg() ||
          MBBI->getOperand(BaseOp + 2).getReg() != X86::NoRegister ||
          !MBBI->getOperand(BaseOp + 3).isImm() ||
          !MBBI->getOperand(BaseOp + 4).isReg() ||
          MBBI->getOperand(BaseOp + 4).getReg() != X86::SS)
        report_fatal_error("malformed IA16 interrupt service frame address");
      FrameSlots.push_back({X86::BP, 1, X86::NoRegister,
                            MBBI->getOperand(BaseOp + 3).getImm(), X86::SS});
    }

    MachineFunction &MF = *MBB.getParent();
    if (IsEntry) {
      // The snapshot is deliberately after the compiler frame setup but
      // before the first body instruction.  Fail closed if a future prologue
      // change introduces an instruction which might alter a 32-bit input
      // before it is saved.
      for (MachineBasicBlock::const_iterator I = MBB.begin(); I != MBBI; ++I) {
        if (I->isDebugInstr() || I->isCFIInstruction())
          continue;
        switch (I->getOpcode()) {
        case X86::PUSH16r:
        case X86::MOV16rr:
        case X86::MOV16ri:
        case X86::MOV16rm:
        case X86::MOV16mr:
        case X86::SUB16ri:
        case X86::SUB16ri8:
        case X86::ADD16ri:
        case X86::ADD16ri8:
        case X86::LEA16r:
        case X86::CLD:
          break;
        default:
          report_fatal_error(
              "IA16 interrupt service prologue may not alter full-width input "
              "registers before capture");
        }
      }
    } else {
      // There must be no register-writing machine operation after the full
      // outputs are installed.  POP BP restores the caller's low BP while
      // preserving the high EBP word; the near RET changes only SP.
      auto I = std::next(MBBI);
      while (I != MBB.end() && (I->isDebugInstr() || I->isCFIInstruction()))
        ++I;
      if (I == MBB.end() || I->getOpcode() != X86::POP16r ||
          I->getNumOperands() == 0 || !I->getOperand(0).isReg() ||
          I->getOperand(0).getReg() != X86::BP ||
          !I->getFlag(MachineInstr::FrameDestroy))
        report_fatal_error(
            "IA16 interrupt service outputs must be installed before POP BP");
      bool FoundReturn = false;
      for (++I; I != MBB.end(); ++I) {
        if (I->isDebugInstr() || I->isCFIInstruction())
          continue;
        if (I->getOpcode() == X86::RET && !FoundReturn) {
          FoundReturn = true;
          continue;
        }
        if (I->getOpcode() != X86::RET)
          report_fatal_error(
              "IA16 interrupt service epilogue may not alter outputs after "
              "commit");
      }
      if (!FoundReturn)
        report_fatal_error(
            "IA16 interrupt service epilogue is missing its near return");
    }

    auto AddAddress = [](MachineInstrBuilder &MIB,
                         const FrameAddress &Address) {
      MIB.addReg(Address.Base)
          .addImm(Address.Scale)
          .addReg(Address.Index)
          .addImm(Address.Displacement)
          .addReg(Address.Segment);
    };
    auto AddVolatileMemory = [&](MachineInstrBuilder &MIB,
                                 MachineMemOperand::Flags Flags,
                                 unsigned Size) {
      MIB.addMemOperand(MF.getMachineMemOperand(
          MachinePointerInfo(), Flags | MachineMemOperand::MOVolatile, Size,
          Align(1)));
    };
    auto LoadFrame = [&](unsigned Slot, Register Dst, unsigned Size) {
      MachineInstrBuilder Load = BuildMI(
          MBB, MBBI, DL,
          TII->get(Size == 4 ? X86::MOV32rm : X86::MOV16rm), Dst);
      AddAddress(Load, FrameSlots[Slot]);
      AddVolatileMemory(Load, MachineMemOperand::MOLoad, Size);
      if (Size == 4)
        Load.setMIFlag(BridgeFlag);
    };
    auto StoreFrame = [&](unsigned Slot, Register Src, unsigned Size) {
      MachineInstrBuilder Store =
          BuildMI(MBB, MBBI, DL,
                  TII->get(Size == 4 ? X86::MOV32mr : X86::MOV16mr));
      AddAddress(Store, FrameSlots[Slot]);
      Store.addReg(Src);
      AddVolatileMemory(Store, MachineMemOperand::MOStore, Size);
      if (Size == 4)
        Store.setMIFlag(BridgeFlag);
    };
    auto AddRegisterAddress = [](MachineInstrBuilder &MIB, Register Base,
                                 int64_t Offset, Register Segment) {
      MIB.addReg(Base)
          .addImm(1)
          .addReg(X86::NoRegister)
          .addImm(Offset)
          .addReg(Segment);
    };
    auto LoadWord = [&](Register Base, int64_t Offset, Register Segment,
                        Register Dst) {
      MachineInstrBuilder Load =
          BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16rm), Dst);
      AddRegisterAddress(Load, Base, Offset, Segment);
      AddVolatileMemory(Load, MachineMemOperand::MOLoad, 2);
    };
    auto StoreWord = [&](Register Base, int64_t Offset, Register Segment,
                         Register Src) {
      MachineInstrBuilder Store =
          BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16mr));
      AddRegisterAddress(Store, Base, Offset, Segment);
      Store.addReg(Src);
      AddVolatileMemory(Store, MachineMemOperand::MOStore, 2);
    };
    auto LoadDWord = [&](Register Base, int64_t Offset, Register Segment,
                         Register Dst) {
      MachineInstrBuilder Load =
          BuildMI(MBB, MBBI, DL, TII->get(X86::MOV32rm), Dst);
      AddRegisterAddress(Load, Base, Offset, Segment);
      AddVolatileMemory(Load, MachineMemOperand::MOLoad, 4);
      Load.setMIFlag(BridgeFlag);
    };
    auto StoreDWord = [&](Register Base, int64_t Offset, Register Segment,
                          Register Src) {
      MachineInstrBuilder Store =
          BuildMI(MBB, MBBI, DL, TII->get(X86::MOV32mr));
      AddRegisterAddress(Store, Base, Offset, Segment);
      Store.addReg(Src);
      AddVolatileMemory(Store, MachineMemOperand::MOStore, 4);
      Store.setMIFlag(BridgeFlag);
    };

    const Register FullRegs[] = {X86::EAX, X86::EBX, X86::ESI, X86::EDI,
                                 X86::EBP};
    if (IsEntry) {
      // Preserve every value that the bridge is about to borrow before using
      // one register for argument decoding or SS-relative address calculation.
      for (unsigned I = 0; I != NumFrameSlots; ++I)
        StoreFrame(I, FullRegs[I], 4);

      // The IA16 near-call arguments are three 16-bit SS offsets at BP+4,
      // BP+6, and BP+8.  The pointer registers can now be reused because all
      // incoming full-width values have already been saved.
      LoadWord(X86::BP, 4, X86::SS, X86::DI); // saved-register image
      LoadWord(X86::BP, 6, X86::SS, X86::SI); // hardware frame
      LoadWord(X86::BP, 8, X86::SS, X86::BX); // full-width state

      for (auto [Offset, SrcOffset] :
           {std::pair<int64_t, int64_t>{0, 0}, {2, 2}, {20, 12}, {22, 14},
            {24, 16}}) {
        LoadWord(X86::DI, SrcOffset, X86::SS, X86::AX);
        StoreWord(X86::BX, Offset, X86::SS, X86::AX);
      }
      for (auto [Slot, StateOffset, SavedOffset] :
           {std::tuple<unsigned, int64_t, int64_t>{0, 4, 4}, {1, 16, 10}}) {
        LoadFrame(Slot, X86::EAX, 4);
        StoreDWord(X86::BX, StateOffset, X86::SS, X86::EAX);
        LoadWord(X86::DI, SavedOffset, X86::SS, X86::AX);
        StoreWord(X86::BX, StateOffset, X86::SS, X86::AX);
      }
      // The low-word copy loop above uses AX, and BX holds the state pointer,
      // but CX/DX remain live from entry. Store each original dword at the
      // same point in the state construction sequence as before.
      StoreDWord(X86::BX, 8, X86::SS, X86::ECX);
      LoadWord(X86::DI, 6, X86::SS, X86::AX);
      StoreWord(X86::BX, 8, X86::SS, X86::AX);
      StoreDWord(X86::BX, 12, X86::SS, X86::EDX);
      LoadWord(X86::DI, 8, X86::SS, X86::AX);
      StoreWord(X86::BX, 12, X86::SS, X86::AX);
      LoadWord(X86::SI, 4, X86::SS, X86::AX); // hardware FLAGS
      StoreWord(X86::BX, 26, X86::SS, X86::AX);
    } else {
      // Commit the editable 16-bit image and FLAGS before installing the four
      // full-width output registers.  The state layout is asserted by Sema;
      // these offsets are therefore a stable compiler ABI.
      LoadWord(X86::BP, 4, X86::SS, X86::DI); // saved-register image
      LoadWord(X86::BP, 6, X86::SS, X86::SI); // hardware frame
      LoadWord(X86::BP, 8, X86::SS, X86::BX); // full-width state
      for (auto [SavedOffset, StateOffset] :
           {std::pair<int64_t, int64_t>{0, 0}, {2, 2}, {12, 20}, {14, 22},
            {16, 24}, {4, 4}, {6, 8}, {8, 12}, {10, 16}}) {
        LoadWord(X86::BX, StateOffset, X86::SS, X86::AX);
        StoreWord(X86::DI, SavedOffset, X86::SS, X86::AX);
      }
      LoadWord(X86::BX, 26, X86::SS, X86::AX);
      StoreWord(X86::SI, 4, X86::SS, X86::AX);

      // The ordinary IA16 epilogue follows with only stack teardown and
      // 16-bit callee-save pops.  This pseudo is placed after the SI/DI pops
      // and immediately before POP BP so these full restores survive RETW.
      LoadDWord(X86::BX, 4, X86::SS, X86::EAX);
      LoadDWord(X86::BX, 8, X86::SS, X86::ECX);
      LoadDWord(X86::BX, 12, X86::SS, X86::EDX);
      // BX is the base for these SS-relative loads, so install its full-width
      // output only after every value using the state pointer has been read.
      LoadDWord(X86::BX, 16, X86::SS, X86::EBX);
      LoadFrame(2, X86::ESI, 4);
      LoadFrame(3, X86::EDI, 4);
      LoadFrame(4, X86::EBP, 4);
    }

    MBB.erase(MBBI);
    return true;
  }
  case X86::IA16_SGDT:
  case X86::IA16_SIDT:
  case X86::IA16_LGDT:
  case X86::IA16_LIDT: {
    unsigned RealOpcode = Opcode == X86::IA16_SGDT ? X86::SGDT32m
                          : Opcode == X86::IA16_SIDT ? X86::SIDT32m
                          : Opcode == X86::IA16_LGDT ? X86::LGDT32m
                                                    : X86::LIDT32m;
    BuildMI(MBB, MBBI, DL, TII->get(RealOpcode))
        .addReg(MBBI->getOperand(0).getReg()).addImm(1).addReg(0)
        .addImm(0).addReg(X86::DS);
    MBB.erase(MBBI);
    return true;
  }
  case X86::IA16_READ_CS:
  case X86::IA16_READ_DS:
  case X86::IA16_READ_ES:
  case X86::IA16_READ_SS:
  case X86::IA16_READ_FS:
  case X86::IA16_READ_GS:
  case X86::IA16_READ_SP: {
    Register Dst = MBBI->getOperand(0).getReg();
    if (Opcode == X86::IA16_READ_SP)
      BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16rr), Dst).addReg(X86::SP);
    else {
      unsigned Seg = Opcode == X86::IA16_READ_CS ? X86::CS
                   : Opcode == X86::IA16_READ_DS ? X86::DS
                   : Opcode == X86::IA16_READ_ES ? X86::ES
                   : Opcode == X86::IA16_READ_FS ? X86::FS
                   : Opcode == X86::IA16_READ_GS ? X86::GS : X86::SS;
      BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16rs), Dst).addReg(Seg);
    }
    MBB.erase(MBBI);
    return true;
  }
  case X86::IA16_WRITE_FS:
  case X86::IA16_WRITE_GS: {
    Register Seg = Opcode == X86::IA16_WRITE_FS ? X86::FS : X86::GS;
    BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16sr), Seg)
        .add(MBBI->getOperand(0));
    MBB.erase(MBBI);
    return true;
  }
  case X86::IA16_READ_CR0: {
    Register Ptr = MBBI->getOperand(0).getReg();
    BuildMI(MBB, MBBI, DL, TII->get(X86::X86_READ_CR0), X86::EAX);
    BuildMI(MBB, MBBI, DL, TII->get(X86::MOV32mr))
        .addReg(Ptr).addImm(1).addReg(0).addImm(0).addReg(X86::SS)
        .addReg(X86::EAX);
    MBB.erase(MBBI);
    return true;
  }
  case X86::IA16_CONTEXT_TRANSFER32:
  case X86::CONTEXT_TRANSFER32: {
    const bool IsIA16 = Opcode == X86::IA16_CONTEXT_TRANSFER32;
    Register Context = MBBI->getOperand(0).getReg();
    Register Source = IsIA16 ? X86::SI : X86::ESI;
    Register Segment = IsIA16 ? X86::SS : X86::DS;
    if (Context != Source)
      BuildMI(MBB, MBBI, DL, TII->get(IsIA16 ? X86::MOV16rr : X86::MOV32rr),
              Source)
          .addReg(Context);
    auto Load32 = [&](unsigned Dst, unsigned Offset) {
      BuildMI(MBB, MBBI, DL, TII->get(X86::MOV32rm), Dst)
          .addReg(Source)
          .addImm(1)
          .addReg(0)
          .addImm(Offset)
          .addReg(Segment);
    };
    auto Store32 = [&](unsigned Src, unsigned Offset) {
      BuildMI(MBB, MBBI, DL, TII->get(X86::MOV32mr))
          .addReg(X86::EDI)
          .addImm(1)
          .addReg(0)
          .addImm(Offset)
          .addReg(X86::ES)
          .addReg(Src);
    };
    BuildMI(MBB, MBBI, DL, TII->get(X86::CLI));
    BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16rm), X86::DX)
        .addReg(Source)
        .addImm(1)
        .addReg(0)
        .addImm(60)
        .addReg(Segment);
    Load32(X86::EBX, 56);
    BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16sr), X86::ES).addReg(X86::DX);
    BuildMI(MBB, MBBI, DL, TII->get(X86::MOV32rr), X86::EDI).addReg(X86::EBX);
    BuildMI(MBB, MBBI, DL, TII->get(X86::SUB32ri8), X86::EDI)
        .addReg(X86::EDI)
        .addImm(56);
    for (unsigned I = 0; I != 14; ++I) {
      Load32(X86::EAX, I * 4);
      Store32(X86::EAX, I * 4);
    }
    BuildMI(MBB, MBBI, DL, TII->get(X86::SUB32ri8), X86::EBX)
        .addReg(X86::EBX)
        .addImm(56);
    BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16sr), X86::SS).addReg(X86::DX);
    BuildMI(MBB, MBBI, DL, TII->get(X86::MOV32rr), X86::ESP).addReg(X86::EBX);
    for (unsigned Reg :
         {X86::EAX, X86::EBX, X86::ECX, X86::EDX, X86::ESI, X86::EDI, X86::EBP})
      BuildMI(MBB, MBBI, DL, TII->get(X86::POP32r), Reg);
    BuildMI(MBB, MBBI, DL, TII->get(X86::POPDS32));
    BuildMI(MBB, MBBI, DL, TII->get(X86::POPES32));
    BuildMI(MBB, MBBI, DL, TII->get(X86::POPFS32));
    BuildMI(MBB, MBBI, DL, TII->get(X86::POPGS32));
    BuildMI(MBB, MBBI, DL, TII->get(X86::IRET32));
    MBB.erase(MBBI);
    return true;
  }
  case X86::ENTER_CPL3_16:
  case X86::ENTER_CPL3_32:
  case X86::RESUME_CPL3: {
    const bool Resume = MBBI->getOpcode() == X86::RESUME_CPL3;
    const int64_t ReturnStack =
        MBBI->getOpcode() == X86::ENTER_CPL3_32 ? 0
                                               : MBBI->getOperand(1).getImm();
    const bool Stack16 = MBBI->getOpcode() == X86::ENTER_CPL3_16 ||
                         (Resume && ReturnStack != 0);
    if (Stack16 && (ReturnStack <= 0 || ReturnStack > 0xffff ||
                    (ReturnStack & 7) != 0))
      report_fatal_error("invalid CPL3 16-bit return stack alias");

    // The context is an x86_context32_t in provider memory. Normalize it into
    // sixteen dwords on the ring-0 stack before loading any client segment,
    // then build the five-dword outer-privilege IRETD frame below it.
    Register Context = MBBI->getOperand(0).getReg();
    BuildMI(MBB, MBBI, DL, TII->get(X86::CLI));
    BuildMI(MBB, MBBI, DL, TII->get(X86::MOV32rr), X86::EBP).addReg(Context);
    BuildMI(MBB, MBBI, DL, TII->get(X86::SUB32ri8), X86::ESP)
        .addReg(X86::ESP)
        .addImm(Stack16 ? 92 : 84);

    auto Load32 = [&](unsigned Dst, unsigned Base, unsigned Offset,
                      unsigned Segment) {
      BuildMI(MBB, MBBI, DL, TII->get(X86::MOV32rm), Dst)
          .addReg(Base)
          .addImm(1)
          .addReg(0)
          .addImm(Offset)
          .addReg(Segment);
    };
    auto LoadWordZeroExtend = [&](unsigned Dst, unsigned Base,
                                  unsigned Offset, unsigned Segment) {
      BuildMI(MBB, MBBI, DL, TII->get(X86::MOVZX32rm16), Dst)
          .addReg(Base)
          .addImm(1)
          .addReg(0)
          .addImm(Offset)
          .addReg(Segment);
    };
    auto Store32 = [&](unsigned Src, unsigned Offset) {
      BuildMI(MBB, MBBI, DL, TII->get(X86::MOV32mr))
          .addReg(X86::ESP)
          .addImm(1)
          .addReg(0)
          .addImm(Offset)
          .addReg(X86::SS)
          .addReg(Src);
    };
    auto LoadStack32 = [&](unsigned Dst, unsigned Offset) {
      BuildMI(MBB, MBBI, DL, TII->get(X86::MOV32rm), Dst)
          .addReg(X86::ESP)
          .addImm(1)
          .addReg(0)
          .addImm(Offset)
          .addReg(X86::SS);
    };
    auto LoadStackWord = [&](unsigned Dst, unsigned Offset) {
      BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16rm), Dst)
          .addReg(X86::ESP)
          .addImm(1)
          .addReg(0)
          .addImm(Offset)
          .addReg(X86::SS);
    };

    for (unsigned Offset = 0; Offset != 28; Offset += 4) {
      Load32(X86::EAX, X86::EBP, Offset, X86::DS);
      Store32(X86::EAX, 20 + Offset);
    }
    for (unsigned I = 0; I != 4; ++I) {
      LoadWordZeroExtend(X86::EAX, X86::EBP, 28 + I * 2, X86::DS);
      Store32(X86::EAX, 20 + 28 + I * 4);
    }
    Load32(X86::EAX, X86::EBP, 36, X86::DS);
    Store32(X86::EAX, 64);
    LoadWordZeroExtend(X86::EAX, X86::EBP, 40, X86::DS);
    Store32(X86::EAX, 68);
    Load32(X86::EAX, X86::EBP, 44, X86::DS);
    Store32(X86::EAX, 72);
    Load32(X86::EAX, X86::EBP, 48, X86::DS);
    Store32(X86::EAX, 76);
    LoadWordZeroExtend(X86::EAX, X86::EBP, 52, X86::DS);
    Store32(X86::EAX, 80);

    // Outer IRETD can restore ordinary user flags but must not hand the client
    // IOPL, nested-task, virtual-8086, or virtual-interrupt control bits.
    // The mask retains status, TF, IF and DF. Only resume also retains AC.
    constexpr unsigned EnterFlagsMask = 0x0fd5;
    constexpr unsigned AlignCheck = 1u << 18;
    for (auto [SourceOffset, DestinationOffset] :
         {std::pair{64, 0}, std::pair{68, 4}, std::pair{76, 12},
          std::pair{80, 16}}) {
      LoadStack32(X86::EAX, SourceOffset);
      Store32(X86::EAX, DestinationOffset);
    }
    LoadStack32(X86::EAX, 72);
    BuildMI(MBB, MBBI, DL, TII->get(X86::AND32ri), X86::EAX)
        .addReg(X86::EAX)
        .addImm(EnterFlagsMask | (Resume ? AlignCheck : 0));
    BuildMI(MBB, MBBI, DL, TII->get(X86::OR32ri8), X86::EAX)
        .addReg(X86::EAX)
        .addImm(2);
    Store32(X86::EAX, 8);

    if (Stack16) {
      // With a 16-bit destination stack, IRETD can inherit our high ESP.
      // LSS changes only the offset representation of this same frame.
      LoadStack32(X86::EAX, 12);
      BuildMI(MBB, MBBI, DL, TII->get(X86::AND32ri), X86::EAX)
          .addReg(X86::EAX)
          .addImm(static_cast<int32_t>(0xffff0000u));
      BuildMI(MBB, MBBI, DL, TII->get(X86::MOVZX32rr16), X86::EDX)
          .addReg(X86::SP);
      BuildMI(MBB, MBBI, DL, TII->get(X86::OR32rr), X86::EAX)
          .addReg(X86::EAX)
          .addReg(X86::EDX);
      Store32(X86::EAX, 84);
      BuildMI(MBB, MBBI, DL, TII->get(X86::MOV32ri), X86::EAX)
          .addImm(ReturnStack);
      Store32(X86::EAX, 88);
    }

    for (auto [Offset, Segment] :
         {std::pair{20 + 28, X86::DS}, std::pair{20 + 32, X86::ES},
          std::pair{20 + 36, X86::FS}, std::pair{20 + 40, X86::GS}}) {
      LoadStackWord(X86::AX, Offset);
      BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16sr), Segment)
          .addReg(X86::AX);
    }

    for (auto [Reg, Offset] :
         {std::pair{X86::EAX, 20}, std::pair{X86::EBX, 24},
          std::pair{X86::ECX, 28}, std::pair{X86::EDX, 32},
          std::pair{X86::ESI, 36}, std::pair{X86::EDI, 40},
          std::pair{X86::EBP, 44}})
      LoadStack32(Reg, Offset);

    if (Stack16)
      BuildMI(MBB, MBBI, DL, TII->get(X86::LSS32rm), X86::ESP)
          .addReg(X86::ESP)
          .addImm(1)
          .addReg(0)
          .addImm(84)
          .addReg(0);
    BuildMI(MBB, MBBI, DL, TII->get(X86::IRET32));
    MBB.erase(MBBI);
    return true;
  }
  case X86::IA16_CONTEXT_TRANSFER_IMMEDIATE: {
    auto Word = [&](unsigned Index) {
      return static_cast<uint16_t>(MBBI->getOperand(Index).getImm());
    };
    auto Emit = [&](unsigned Op) { return BuildMI(MBB, MBBI, DL, TII->get(Op)); };
    auto SetRegister = [&](MCRegister Reg, unsigned Value) {
      Emit(X86::MOV16ri).addReg(Reg, RegState::Define).addImm(Value);
    };
    auto ReserveRecord = [&] {
      Emit(X86::SUB16ri8)
          .addReg(X86::DI, RegState::Define)
          .addReg(X86::DI)
          .addImm(20);
    };

    Emit(X86::CLI);
    SetRegister(X86::DX, Word(9));
    Emit(X86::MOV16sr).addReg(X86::ES, RegState::Define).addReg(X86::DX);
    SetRegister(X86::DI, Word(10));
    ReserveRecord();
    Emit(X86::XOR16rr)
        .addReg(X86::AX, RegState::Define)
        .addReg(X86::AX, RegState::Undef)
        .addReg(X86::AX, RegState::Undef);
    SetRegister(X86::CX, 10);
    Emit(X86::CLD);
    Emit(X86::REP_STOSW_16);
    for (int I = 0; I != 10; ++I) {
      uint16_t Value = I == 9 ? Word(13) & ~0x0200 : Word(I);
      if (Value)
        Emit(X86::MOV16mi)
            .addReg(X86::DI)
            .addImm(1)
            .addReg(0)
            .addImm(I * 2 - 20)
            .addReg(X86::ES)
            .addImm(Value);
    }

    ReserveRecord();
    // The next instruction consumes the interrupt shadow from MOV SS.
    Emit(X86::MOV16sr).addReg(X86::SS, RegState::Define).addReg(X86::DX);
    Emit(X86::MOV16rr).addReg(X86::SP, RegState::Define).addReg(X86::DI);
    for (MCRegister Reg :
         {X86::AX, X86::BX, X86::CX, X86::DX, X86::SI, X86::DI, X86::BP})
      Emit(X86::POP16r).addReg(Reg, RegState::Define);
    Emit(X86::POPDS16);
    Emit(X86::POPES16);
    Emit(X86::POPF16);
    if (Word(13) & 0x0200)
      Emit(X86::STI);
    Emit(X86::FARJMP16i).addImm(Word(12)).addImm(Word(11));
    MBB.erase(MBBI);
    return true;
  }
  case X86::IA16_CONTEXT_TRANSFER:
  case X86::IA16_CONTEXT_TRANSFER_DIRECT: {
    // This pseudo is expanded only after register allocation. Copy its
    // normalized SS record address to SI before any scratch register is
    // changed; every source load below is explicitly SS:SI-relative.
    const bool IsDirect = Opcode == X86::IA16_CONTEXT_TRANSFER_DIRECT;
    Register Context = MBBI->getOperand(0).getReg();
    if (Context != X86::SI)
      BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16rr), X86::SI).addReg(Context);

    auto LoadContextWord = [&](unsigned Dst, unsigned Offset,
                               MCRegister Segment = X86::SS) {
      BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16rm), Dst)
          .addReg(X86::SI)
          .addImm(1)
          .addReg(0)
          .addImm(Offset)
          .addReg(Segment);
    };
    auto StoreDestinationWord = [&](unsigned Src, unsigned Offset) {
      BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16mr))
          .addReg(X86::DI)
          .addImm(1)
          .addReg(0)
          .addImm(Offset)
          .addReg(X86::ES)
          .addReg(Src);
    };

    // Read target SS:SP while SS still names the source snapshot. The
    // destination record is placed below the requested final SP, so its
    // leading word is exactly the value consumed by the first POP.
    LoadContextWord(X86::DX, 18); // target SS
    LoadContextWord(X86::DI, 20); // target SP
    const unsigned RecordSize = IsDirect ? 20 : 24;
    BuildMI(MBB, MBBI, DL, TII->get(X86::SUB16ri), X86::DI)
        .addReg(X86::DI)
        .addImm(RecordSize);
    BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16rr), X86::BX).addReg(X86::DI);

    // ES is a scratch segment for the destination writes. It is loaded before
    // SS changes, and no instruction is inserted between MOV SS and MOV SP
    // below, preserving the 8086 interrupt shadow around the stack switch.
    BuildMI(MBB, MBBI, DL, TII->get(X86::CLI));
    BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16sr), X86::ES).addReg(X86::DX);

    // The first nine words (AX..BP, DS, ES) are already in POP order.
    // Copy them as a contiguous block. The destination scratch is required
    // to be disjoint from the private source; the 16-bit indices wrap just
    // as the individual word accesses do. Mask interrupts before changing
    // DS, since it temporarily addresses the old stack rather than C data.
    BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16rs), X86::AX)
        .addReg(X86::SS);
    BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16sr), X86::DS)
        .addReg(X86::AX);
    BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16ri), X86::CX).addImm(9);
    BuildMI(MBB, MBBI, DL, TII->get(X86::CLD));
    BuildMI(MBB, MBBI, DL, TII->get(X86::REP_MOVSW_16));

    // SI and DI now point past the nine copied words. The remaining source
    // fields are SS, SP, CS, IP, FLAGS; the IRET frame requires IP, CS, FLAGS.
    if (!IsDirect) {
      LoadContextWord(X86::AX, 6, 0); // IP, DS now names the source stack
      StoreDestinationWord(X86::AX, 0);
      LoadContextWord(X86::AX, 4, 0); // CS
      StoreDestinationWord(X86::AX, 2);
    }
    LoadContextWord(X86::AX, 8, 0); // FLAGS
    // Both source forms supply the original FLAGS, so normalize the word
    // before writing the destination. POPF in the direct form must also clear
    // IF/TF until the final far jump.
    BuildMI(MBB, MBBI, DL, TII->get(X86::AND16ri), X86::AX)
        .addReg(X86::AX)
        .addImm(IsDirect ? 0x0cd5 : 0x0fd5);
    BuildMI(MBB, MBBI, DL, TII->get(X86::OR16ri8), X86::AX)
        .addReg(X86::AX)
        .addImm(2);
    StoreDestinationWord(X86::AX, IsDirect ? 0 : 4);

    // Complete the stack switch as one adjacent MOV SS/MOV SP pair. BX is
    // then the destination record base used by the POP sequence.
    BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16sr), X86::SS).addReg(X86::DX);
    BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16rr), X86::SP).addReg(X86::BX);

    for (unsigned Reg :
         {X86::AX, X86::BX, X86::CX, X86::DX, X86::SI, X86::DI, X86::BP})
      BuildMI(MBB, MBBI, DL, TII->get(X86::POP16r), Reg);
    BuildMI(MBB, MBBI, DL, TII->get(X86::POPDS16));
    BuildMI(MBB, MBBI, DL, TII->get(X86::POPES16));

    if (!IsDirect) {
      BuildMI(MBB, MBBI, DL, TII->get(X86::IRET16));
    } else {
      BuildMI(MBB, MBBI, DL, TII->get(X86::POPF16));
      const unsigned Flags = MBBI->getOperand(3).getImm();
      if (Flags & 0x0200)
        BuildMI(MBB, MBBI, DL, TII->get(X86::STI));
      BuildMI(MBB, MBBI, DL, TII->get(X86::FARJMP16i))
          .addImm(MBBI->getOperand(1).getImm())  // IP
          .addImm(MBBI->getOperand(2).getImm()); // CS
    }

    MBB.erase(MBBI);
    return true;
  }
  case X86::FAR_LOAD16:
  case X86::FAR_LOAD8:
  case X86::FAR_LOAD16_DISP:
  case X86::FAR_LOAD8_DISP:
  case X86::ZZZ_IA16_FAR_LOAD32: {
    // Expand to: MOV ES, seg; MOV dst, ES:[off]
    // Peephole: if seg and off come from adjacent MOV16rm loads (a far pointer
    // load from memory), use LES16rm instead to combine them.
    bool IsLoad8 = Opcode == X86::FAR_LOAD8 ||
                   Opcode == X86::FAR_LOAD8_DISP;
    bool IsLoad32 = Opcode == X86::ZZZ_IA16_FAR_LOAD32;
    bool HasDisp = Opcode == X86::FAR_LOAD16_DISP ||
                   Opcode == X86::FAR_LOAD8_DISP;
    Register Dst = MBBI->getOperand(0).getReg();
    Register Seg = MBBI->getOperand(1).getReg();
    Register Off = MBBI->getOperand(2).getReg();
    int64_t Disp = HasDisp ? MBBI->getOperand(3).getImm() : 0;
    unsigned MemOpc = IsLoad8    ? X86::MOV8rm
                      : IsLoad32 ? X86::MOV32rm
                                 : X86::MOV16rm;

    MachineInstr *OffMI = findDefiningMOV16rm(MBB, MBBI, Off, TRI);
    MachineInstr *SegMI = findDefiningMOV16rm(MBB, MBBI, Seg, TRI);

    if (isAdjacentFarPtrLoad(OffMI, SegMI, MI, TRI)) {
      // Use LES16rm: loads [mem] into Off and [mem+2] into ES.
      // Rewrite the offset load into LES16rm (reuses same memory operands).
      BuildMI(MBB, MBBI, DL, TII->get(X86::LES16rm), Off)
          .addReg(OffMI->getOperand(1).getReg())   // base
          .addImm(OffMI->getOperand(2).getImm())    // scale
          .addReg(OffMI->getOperand(3).getReg())     // index
          .addImm(OffMI->getOperand(4).getImm())     // disp
          .addReg(OffMI->getOperand(5).getReg())     // segment
          .cloneMergedMemRefs({OffMI, SegMI});
      // Now do the actual far memory access using ES:[Off].
      BuildMI(MBB, MBBI, DL, TII->get(MemOpc), Dst)
          .addReg(Off)
          .addImm(1)
          .addReg(0)
          .addImm(Disp)
          .addReg(X86::ES)
          .cloneMemRefs(*MBBI);
      // Erase the original MOV16rm instructions for seg and off.
      SegMI->eraseFromParent();
      OffMI->eraseFromParent();
    } else if (Seg == X86::SS || Seg == X86::CS) {
      // A fixed SS/CS segment is already the required address context. Do not
      // route it through ES, which would change segment state and could alter
      // the meaning of an overlapping or aliased segment descriptor.
      BuildMI(MBB, MBBI, DL, TII->get(MemOpc), Dst)
          .addReg(Off)
          .addImm(1)
          .addReg(0)
          .addImm(Disp)
          .addReg(Seg)
          .cloneMemRefs(*MBBI);
    } else {
      // Default expansion: MOV ES, seg; MOV dst, ES:[off]
      if (!isESLoadedFrom(MBB, MBBI, Seg, TRI))
        BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16sr), X86::ES).addReg(Seg);
      BuildMI(MBB, MBBI, DL, TII->get(MemOpc), Dst)
          .addReg(Off)
          .addImm(1)
          .addReg(0)
          .addImm(Disp)
          .addReg(X86::ES)
          .cloneMemRefs(*MBBI);
    }
    MBB.erase(MBBI);
    return true;
  }
  case X86::ZZZ_IA16_SS_LOAD32:
  case X86::ZZZ_IA16_CS_LOAD32:
  case X86::ZZZ_IA16_NEAR_LOAD32: {
    Register Dst = MBBI->getOperand(0).getReg();
    Register Off = MBBI->getOperand(1).getReg();
    Register Seg = Opcode == X86::ZZZ_IA16_SS_LOAD32   ? X86::SS
                   : Opcode == X86::ZZZ_IA16_CS_LOAD32 ? X86::CS
                                                       : X86::DS;
    BuildMI(MBB, MBBI, DL, TII->get(X86::MOV32rm), Dst)
        .addReg(Off)
        .addImm(1)
        .addReg(0)
        .addImm(0)
        .addReg(Seg)
        .cloneMemRefs(*MBBI);
    MBB.erase(MBBI);
    return true;
  }
  case X86::FAR_STORE16:
  case X86::FAR_STORE8:
  case X86::FAR_STORE16_DISP:
  case X86::FAR_STORE8_DISP:
  case X86::ZZZ_IA16_FAR_STORE32: {
    bool IsStore8 = Opcode == X86::FAR_STORE8 ||
                    Opcode == X86::FAR_STORE8_DISP;
    bool IsStore32 = Opcode == X86::ZZZ_IA16_FAR_STORE32;
    bool HasDisp = Opcode == X86::FAR_STORE16_DISP ||
                   Opcode == X86::FAR_STORE8_DISP;
    Register Seg = MBBI->getOperand(0).getReg();
    Register Off = MBBI->getOperand(1).getReg();
    Register Val = MBBI->getOperand(2).getReg();
    int64_t Disp = HasDisp ? MBBI->getOperand(3).getImm() : 0;
    unsigned MemOpc = IsStore8    ? X86::MOV8mr
                      : IsStore32 ? X86::MOV32mr
                                  : X86::MOV16mr;

    MachineInstr *OffMI = findDefiningMOV16rm(MBB, MBBI, Off, TRI);
    MachineInstr *SegMI = findDefiningMOV16rm(MBB, MBBI, Seg, TRI);

    // The value operand still needs its GPR after ES has been set.
    if (!TRI->regsOverlap(Seg, Val) &&
        isAdjacentFarPtrLoad(OffMI, SegMI, MI, TRI)) {
      // Use LES16rm to load far pointer, then store through ES:[Off].
      BuildMI(MBB, MBBI, DL, TII->get(X86::LES16rm), Off)
          .addReg(OffMI->getOperand(1).getReg())
          .addImm(OffMI->getOperand(2).getImm())
          .addReg(OffMI->getOperand(3).getReg())
          .addImm(OffMI->getOperand(4).getImm())
          .addReg(OffMI->getOperand(5).getReg())
          .cloneMergedMemRefs({OffMI, SegMI});
      BuildMI(MBB, MBBI, DL, TII->get(MemOpc))
          .addReg(Off)
          .addImm(1)
          .addReg(0)
          .addImm(Disp)
          .addReg(X86::ES)
          .addReg(Val)
          .cloneMemRefs(*MBBI);
      SegMI->eraseFromParent();
      OffMI->eraseFromParent();
    } else if (Seg == X86::SS || Seg == X86::CS) {
      BuildMI(MBB, MBBI, DL, TII->get(MemOpc))
          .addReg(Off)
          .addImm(1)
          .addReg(0)
          .addImm(Disp)
          .addReg(Seg)
          .addReg(Val)
          .cloneMemRefs(*MBBI);
    } else {
      // Default expansion: MOV ES, seg; MOV val, ES:[off]
      if (!isESLoadedFrom(MBB, MBBI, Seg, TRI))
        BuildMI(MBB, MBBI, DL, TII->get(X86::MOV16sr), X86::ES).addReg(Seg);
      BuildMI(MBB, MBBI, DL, TII->get(MemOpc))
          .addReg(Off)
          .addImm(1)
          .addReg(0)
          .addImm(Disp)
          .addReg(X86::ES)
          .addReg(Val)
          .cloneMemRefs(*MBBI);
    }
    MBB.erase(MBBI);
    return true;
  }
  case X86::ZZZ_IA16_SS_STORE32:
  case X86::ZZZ_IA16_CS_STORE32:
  case X86::ZZZ_IA16_NEAR_STORE32: {
    Register Off = MBBI->getOperand(0).getReg();
    Register Val = MBBI->getOperand(1).getReg();
    Register Seg = Opcode == X86::ZZZ_IA16_SS_STORE32   ? X86::SS
                   : Opcode == X86::ZZZ_IA16_CS_STORE32 ? X86::CS
                                                        : X86::DS;
    BuildMI(MBB, MBBI, DL, TII->get(X86::MOV32mr))
        .addReg(Off)
        .addImm(1)
        .addReg(0)
        .addImm(0)
        .addReg(Seg)
        .addReg(Val)
        .cloneMemRefs(*MBBI);
    MBB.erase(MBBI);
    return true;
  }
  case X86::RET: {
    // Adjust stack to erase error code
    int64_t StackAdj = MBBI->getOperand(0).getImm();
    MachineInstrBuilder MIB;
    bool IsFarCall = isIA16FarFunction(MBB.getParent()->getFunction());
    bool IsFarHandler32 =
        MBB.getParent()->getFunction().hasFnAttribute("x86-far-handler32");
    if (IsFarHandler32 && StackAdj != 0)
      report_fatal_error("x86-far-handler32 return cannot pop stack arguments");
    auto getRetOpcode = [&]() {
      if (IsFarHandler32)
        return X86::LRET32;
      if (IsFarCall && STI->isIA16()) return X86::LRET16;
      if (STI->is64Bit()) return X86::RET64;
      if (STI->isIA16()) return X86::RET16;
      return X86::RET32;
    };
    auto getRetIOpcode = [&]() {
      if (IsFarCall && STI->isIA16()) return X86::LRETI16;
      if (STI->is64Bit()) return X86::RETI64;
      if (STI->isIA16()) return X86::RETI16;
      return X86::RETI32;
    };
    if (StackAdj == 0) {
      MIB = BuildMI(MBB, MBBI, DL, TII->get(getRetOpcode()));
    } else if (isUInt<16>(StackAdj)) {
      MIB = BuildMI(MBB, MBBI, DL, TII->get(getRetIOpcode()))
                .addImm(StackAdj);
    } else {
      assert(!STI->is64Bit() &&
             "shouldn't need to do this for x86_64 targets!");
      // A ret can only handle immediates as big as 2**16-1.  If we need to pop
      // off bytes before the return address, we must do it manually.
      unsigned PopOpc = STI->isIA16() ? X86::POP16r : X86::POP32r;
      unsigned PushOpc = STI->isIA16() ? X86::PUSH16r : X86::PUSH32r;
      Register TmpReg = STI->isIA16() ? X86::CX : X86::ECX;
      BuildMI(MBB, MBBI, DL, TII->get(PopOpc)).addReg(TmpReg, RegState::Define);
      X86FL->emitSPUpdate(MBB, MBBI, DL, StackAdj, /*InEpilogue=*/true);
      BuildMI(MBB, MBBI, DL, TII->get(PushOpc)).addReg(TmpReg);
      MIB = BuildMI(MBB, MBBI, DL, TII->get(getRetOpcode()));
    }
    for (unsigned I = 1, E = MBBI->getNumOperands(); I != E; ++I)
      MIB.add(MBBI->getOperand(I));
    MBB.erase(MBBI);
    return true;
  }
  case X86::RET32: {
    if (!MBB.getParent()->getFunction().hasFnAttribute("x86-far-handler32"))
      return false;
    for (const MachineOperand &MO : MBBI->operands())
      if (!MO.isImplicit())
        report_fatal_error(
            "x86-far-handler32 return unexpectedly has explicit operands");
    MachineInstrBuilder MIB =
        BuildMI(MBB, MBBI, DL, TII->get(X86::LRET32));
    for (const MachineOperand &MO : MBBI->operands())
      MIB.add(MO);
    MBB.erase(MBBI);
    return true;
  }
  case X86::RETI32:
    if (MBB.getParent()->getFunction().hasFnAttribute("x86-far-handler32"))
      report_fatal_error("x86-far-handler32 cannot return with stack cleanup");
    return false;
  case X86::LCMPXCHG16B_SAVE_RBX: {
    // Perform the following transformation.
    // SaveRbx = pseudocmpxchg Addr, <4 opds for the address>, InArg, SaveRbx
    // =>
    // RBX = InArg
    // actualcmpxchg Addr
    // RBX = SaveRbx
    const MachineOperand &InArg = MBBI->getOperand(6);
    Register SaveRbx = MBBI->getOperand(7).getReg();

    // Copy the input argument of the pseudo into the argument of the
    // actual instruction.
    // NOTE: We don't copy the kill flag since the input might be the same reg
    // as one of the other operands of LCMPXCHG16B.
    TII->copyPhysReg(MBB, MBBI, DL, X86::RBX, InArg.getReg(), false);
    // Create the actual instruction.
    MachineInstr *NewInstr = BuildMI(MBB, MBBI, DL, TII->get(X86::LCMPXCHG16B));
    // Copy the operands related to the address. If we access a frame variable,
    // we need to replace the RBX base with SaveRbx, as RBX has another value.
    const MachineOperand &Base = MBBI->getOperand(1);
    if (Base.getReg() == X86::RBX || Base.getReg() == X86::EBX)
      NewInstr->addOperand(MachineOperand::CreateReg(
          Base.getReg() == X86::RBX
              ? SaveRbx
              : Register(TRI->getSubReg(SaveRbx, X86::sub_32bit)),
          /*IsDef=*/false));
    else
      NewInstr->addOperand(Base);
    for (unsigned Idx = 1 + 1; Idx < 1 + X86::AddrNumOperands; ++Idx)
      NewInstr->addOperand(MBBI->getOperand(Idx));
    NewInstr->getOperand(7).setIsDead(MBBI->getOperand(11).isDead());
    // Finally, restore the value of RBX.
    TII->copyPhysReg(MBB, MBBI, DL, X86::RBX, SaveRbx,
                     /*SrcIsKill*/ true);

    // Delete the pseudo.
    MBBI->eraseFromParent();
    return true;
  }
  // Loading/storing mask pairs requires two kmov operations. The second one of
  // these needs a 2 byte displacement relative to the specified address (with
  // 32 bit spill size). The pairs of 1bit masks up to 16 bit masks all use the
  // same spill size, they all are stored using MASKPAIR16STORE, loaded using
  // MASKPAIR16LOAD.
  //
  // The displacement value might wrap around in theory, thus the asserts in
  // both cases.
  case X86::MASKPAIR16LOAD: {
    int64_t Disp = MBBI->getOperand(1 + X86::AddrDisp).getImm();
    assert(Disp >= 0 && Disp <= INT32_MAX - 2 && "Unexpected displacement");
    Register Reg = MBBI->getOperand(0).getReg();
    bool DstIsDead = MBBI->getOperand(0).isDead();
    Register Reg0 = TRI->getSubReg(Reg, X86::sub_mask_0);
    Register Reg1 = TRI->getSubReg(Reg, X86::sub_mask_1);

    auto MIBLo =
        BuildMI(MBB, MBBI, DL, TII->get(GET_EGPR_IF_ENABLED(X86::KMOVWkm)))
            .addReg(Reg0, RegState::Define | getDeadRegState(DstIsDead));
    auto MIBHi =
        BuildMI(MBB, MBBI, DL, TII->get(GET_EGPR_IF_ENABLED(X86::KMOVWkm)))
            .addReg(Reg1, RegState::Define | getDeadRegState(DstIsDead));

    for (int i = 0; i < X86::AddrNumOperands; ++i) {
      MIBLo.add(MBBI->getOperand(1 + i));
      if (i == X86::AddrDisp)
        MIBHi.addImm(Disp + 2);
      else
        MIBHi.add(MBBI->getOperand(1 + i));
    }

    // Split the memory operand, adjusting the offset and size for the halves.
    MachineMemOperand *OldMMO = MBBI->memoperands().front();
    MachineFunction *MF = MBB.getParent();
    MachineMemOperand *MMOLo = MF->getMachineMemOperand(OldMMO, 0, 2);
    MachineMemOperand *MMOHi = MF->getMachineMemOperand(OldMMO, 2, 2);

    MIBLo.setMemRefs(MMOLo);
    MIBHi.setMemRefs(MMOHi);

    // Delete the pseudo.
    MBB.erase(MBBI);
    return true;
  }
  case X86::MASKPAIR16STORE: {
    int64_t Disp = MBBI->getOperand(X86::AddrDisp).getImm();
    assert(Disp >= 0 && Disp <= INT32_MAX - 2 && "Unexpected displacement");
    Register Reg = MBBI->getOperand(X86::AddrNumOperands).getReg();
    bool SrcIsKill = MBBI->getOperand(X86::AddrNumOperands).isKill();
    Register Reg0 = TRI->getSubReg(Reg, X86::sub_mask_0);
    Register Reg1 = TRI->getSubReg(Reg, X86::sub_mask_1);

    auto MIBLo =
        BuildMI(MBB, MBBI, DL, TII->get(GET_EGPR_IF_ENABLED(X86::KMOVWmk)));
    auto MIBHi =
        BuildMI(MBB, MBBI, DL, TII->get(GET_EGPR_IF_ENABLED(X86::KMOVWmk)));

    for (int i = 0; i < X86::AddrNumOperands; ++i) {
      MIBLo.add(MBBI->getOperand(i));
      if (i == X86::AddrDisp)
        MIBHi.addImm(Disp + 2);
      else
        MIBHi.add(MBBI->getOperand(i));
    }
    MIBLo.addReg(Reg0, getKillRegState(SrcIsKill));
    MIBHi.addReg(Reg1, getKillRegState(SrcIsKill));

    // Split the memory operand, adjusting the offset and size for the halves.
    MachineMemOperand *OldMMO = MBBI->memoperands().front();
    MachineFunction *MF = MBB.getParent();
    MachineMemOperand *MMOLo = MF->getMachineMemOperand(OldMMO, 0, 2);
    MachineMemOperand *MMOHi = MF->getMachineMemOperand(OldMMO, 2, 2);

    MIBLo.setMemRefs(MMOLo);
    MIBHi.setMemRefs(MMOHi);

    // Delete the pseudo.
    MBB.erase(MBBI);
    return true;
  }
  case X86::MWAITX_SAVE_RBX: {
    // Perform the following transformation.
    // SaveRbx = pseudomwaitx InArg, SaveRbx
    // =>
    // [E|R]BX = InArg
    // actualmwaitx
    // [E|R]BX = SaveRbx
    const MachineOperand &InArg = MBBI->getOperand(1);
    // Copy the input argument of the pseudo into the argument of the
    // actual instruction.
    TII->copyPhysReg(MBB, MBBI, DL, X86::EBX, InArg.getReg(), InArg.isKill());
    // Create the actual instruction.
    BuildMI(MBB, MBBI, DL, TII->get(X86::MWAITXrrr));
    // Finally, restore the value of RBX.
    Register SaveRbx = MBBI->getOperand(2).getReg();
    TII->copyPhysReg(MBB, MBBI, DL, X86::RBX, SaveRbx, /*SrcIsKill*/ true);
    // Delete the pseudo.
    MBBI->eraseFromParent();
    return true;
  }
  case TargetOpcode::ICALL_BRANCH_FUNNEL:
    expandICallBranchFunnel(&MBB, MBBI);
    return true;
  case X86::PLDTILECFGV: {
    MI.setDesc(TII->get(GET_EGPR_IF_ENABLED(X86::LDTILECFG)));
    return true;
  }
  case X86::PTILELOADDV:
  case X86::PTILELOADDT1V:
  case X86::PTILELOADDRSV:
  case X86::PTILELOADDRST1V:
  case X86::PTCVTROWD2PSrteV:
  case X86::PTCVTROWD2PSrtiV:
  case X86::PTCVTROWPS2BF16HrteV:
  case X86::PTCVTROWPS2BF16HrtiV:
  case X86::PTCVTROWPS2BF16LrteV:
  case X86::PTCVTROWPS2BF16LrtiV:
  case X86::PTCVTROWPS2PHHrteV:
  case X86::PTCVTROWPS2PHHrtiV:
  case X86::PTCVTROWPS2PHLrteV:
  case X86::PTCVTROWPS2PHLrtiV:
  case X86::PTILEMOVROWrteV:
  case X86::PTILEMOVROWrtiV:
  case X86::ACE_PTCVTROWD2PSrteV:
  case X86::ACE_PTCVTROWD2PSrtiV:
  case X86::ACE_PTCVTROWPS2BF16HrteV:
  case X86::ACE_PTCVTROWPS2BF16HrtiV:
  case X86::ACE_PTCVTROWPS2BF16LrteV:
  case X86::ACE_PTCVTROWPS2BF16LrtiV:
  case X86::ACE_PTCVTROWPS2PHHrteV:
  case X86::ACE_PTCVTROWPS2PHHrtiV:
  case X86::ACE_PTCVTROWPS2PHLrteV:
  case X86::ACE_PTCVTROWPS2PHLrtiV:
  case X86::ACE_PTILEMOVROWrteV:
  case X86::ACE_PTILEMOVROWrtiV: {
    for (unsigned i = 2; i > 0; --i)
      MI.removeOperand(i);
    unsigned Opc;
    switch (Opcode) {
    case X86::PTILELOADDRSV:
      Opc = GET_EGPR_IF_ENABLED(X86::TILELOADDRS);
      break;
    case X86::PTILELOADDRST1V:
      Opc = GET_EGPR_IF_ENABLED(X86::TILELOADDRST1);
      break;
    case X86::PTILELOADDV:
      Opc = GET_EGPR_IF_ENABLED(X86::TILELOADD);
      break;
    case X86::PTILELOADDT1V:
      Opc = GET_EGPR_IF_ENABLED(X86::TILELOADDT1);
      break;
    case X86::PTCVTROWD2PSrteV:
    case X86::ACE_PTCVTROWD2PSrteV:
      Opc = X86::TCVTROWD2PSrte;
      break;
    case X86::PTCVTROWD2PSrtiV:
    case X86::ACE_PTCVTROWD2PSrtiV:
      Opc = X86::TCVTROWD2PSrti;
      break;
    case X86::PTCVTROWPS2BF16HrteV:
    case X86::ACE_PTCVTROWPS2BF16HrteV:
      Opc = X86::TCVTROWPS2BF16Hrte;
      break;
    case X86::PTCVTROWPS2BF16HrtiV:
    case X86::ACE_PTCVTROWPS2BF16HrtiV:
      Opc = X86::TCVTROWPS2BF16Hrti;
      break;
    case X86::PTCVTROWPS2BF16LrteV:
    case X86::ACE_PTCVTROWPS2BF16LrteV:
      Opc = X86::TCVTROWPS2BF16Lrte;
      break;
    case X86::PTCVTROWPS2BF16LrtiV:
    case X86::ACE_PTCVTROWPS2BF16LrtiV:
      Opc = X86::TCVTROWPS2BF16Lrti;
      break;
    case X86::PTCVTROWPS2PHHrteV:
    case X86::ACE_PTCVTROWPS2PHHrteV:
      Opc = X86::TCVTROWPS2PHHrte;
      break;
    case X86::PTCVTROWPS2PHHrtiV:
    case X86::ACE_PTCVTROWPS2PHHrtiV:
      Opc = X86::TCVTROWPS2PHHrti;
      break;
    case X86::PTCVTROWPS2PHLrteV:
    case X86::ACE_PTCVTROWPS2PHLrteV:
      Opc = X86::TCVTROWPS2PHLrte;
      break;
    case X86::PTCVTROWPS2PHLrtiV:
    case X86::ACE_PTCVTROWPS2PHLrtiV:
      Opc = X86::TCVTROWPS2PHLrti;
      break;
    case X86::PTILEMOVROWrteV:
    case X86::ACE_PTILEMOVROWrteV:
      Opc = X86::TILEMOVROWrte;
      break;
    case X86::PTILEMOVROWrtiV:
    case X86::ACE_PTILEMOVROWrtiV:
      Opc = X86::TILEMOVROWrti;
      break;
    default:
      llvm_unreachable("Unexpected Opcode");
    }
    MI.setDesc(TII->get(Opc));
    return true;
  }
  case X86::PTCMMIMFP16PSV:
  case X86::PTCMMRLFP16PSV:
  case X86::PTDPBSSDV:
  case X86::PTDPBSUDV:
  case X86::PTDPBUSDV:
  case X86::PTDPBUUDV:
  case X86::PTDPBF16PSV:
  case X86::PTDPFP16PSV:
  case X86::PTDPBF8PSV:
  case X86::PTDPBHF8PSV:
  case X86::PTDPHBF8PSV:
  case X86::PTDPHF8PSV: {
    MI.untieRegOperand(4);
    for (unsigned i = 3; i > 0; --i)
      MI.removeOperand(i);
    unsigned Opc;
    switch (Opcode) {
      // clang-format off
    case X86::PTCMMIMFP16PSV:  Opc = X86::TCMMIMFP16PS; break;
    case X86::PTCMMRLFP16PSV:  Opc = X86::TCMMRLFP16PS; break;
    case X86::PTDPBSSDV:   Opc = X86::TDPBSSD; break;
    case X86::PTDPBSUDV:   Opc = X86::TDPBSUD; break;
    case X86::PTDPBUSDV:   Opc = X86::TDPBUSD; break;
    case X86::PTDPBUUDV:   Opc = X86::TDPBUUD; break;
    case X86::PTDPBF16PSV: Opc = X86::TDPBF16PS; break;
    case X86::PTDPFP16PSV: Opc = X86::TDPFP16PS; break;
    case X86::PTDPBF8PSV: Opc = X86::TDPBF8PS; break;
    case X86::PTDPBHF8PSV: Opc = X86::TDPBHF8PS; break;
    case X86::PTDPHBF8PSV: Opc = X86::TDPHBF8PS; break;
    case X86::PTDPHF8PSV: Opc = X86::TDPHF8PS; break;
    // clang-format on
    default:
      llvm_unreachable("Unexpected Opcode");
    }
    MI.setDesc(TII->get(Opc));
    MI.tieOperands(0, 1);
    return true;
  }
  case X86::PTOP2PHPStrrV:
  case X86::PTOP2BF16PStrrV:
  case X86::PTOP4BUUDtrrV:
  case X86::PTOP4BUSDtrrV:
  case X86::PTOP4BSSDtrrV:
  case X86::PTOP4BSUDtrrV: {
    MI.untieRegOperand(3);
    for (unsigned i = 2; i > 0; --i)
      MI.removeOperand(i);
    unsigned Opc = 0;
    switch (Opcode) {
    case X86::PTOP2PHPStrrV:
      Opc = X86::TOP2PHPStrr;
      break;
    case X86::PTOP2BF16PStrrV:
      Opc = X86::TOP2BF16PStrr;
      break;
    case X86::PTOP4BUUDtrrV:
      Opc = X86::TOP4BUUDtrr;
      break;
    case X86::PTOP4BUSDtrrV:
      Opc = X86::TOP4BUSDtrr;
      break;
    case X86::PTOP4BSSDtrrV:
      Opc = X86::TOP4BSSDtrr;
      break;
    case X86::PTOP4BSUDtrrV:
      Opc = X86::TOP4BSUDtrr;
      break;
    default:
      llvm_unreachable("Unexpected ACE opcode");
    }
    MI.setDesc(TII->get(Opc));
    MI.tieOperands(0, 1);
    return true;
  }
  case X86::PTOP4MXHF8PStrriV:
  case X86::PTOP4MXBHF8PStrriV:
  case X86::PTOP4MXHBF8PStrriV:
  case X86::PTOP4MXBF8PStrriV:
  case X86::PTOP4MXBSSPStrriV: {
    MI.untieRegOperand(4);
    for (unsigned i = 2; i > 0; --i)
      MI.removeOperand(i);
    unsigned ImmVal = MI.getOperand(1).getImm();
    MI.removeOperand(1);
    unsigned Opc = 0;
    switch (Opcode) {
    case X86::PTOP4MXHF8PStrriV:
      Opc = X86::TOP4MXHF8PStrri;
      break;
    case X86::PTOP4MXBHF8PStrriV:
      Opc = X86::TOP4MXBHF8PStrri;
      break;
    case X86::PTOP4MXHBF8PStrriV:
      Opc = X86::TOP4MXHBF8PStrri;
      break;
    case X86::PTOP4MXBF8PStrriV:
      Opc = X86::TOP4MXBF8PStrri;
      break;
    case X86::PTOP4MXBSSPStrriV:
      Opc = X86::TOP4MXBSSPStrri;
      break;
    default:
      llvm_unreachable("Unexpected ACE TOP4MX opcode");
    }
    MI.setDesc(TII->get(Opc));
    MI.addOperand(MachineOperand::CreateImm(ImmVal));
    MI.tieOperands(0, 1);
    return true;
  }
  case X86::PTOP1PStrrV: {
    MI.untieRegOperand(3);
    for (unsigned i = 2; i > 0; --i)
      MI.removeOperand(i);
    unsigned Rnd = MI.getOperand(4).getImm();
    bool HasRC = Rnd != X86::STATIC_ROUNDING::CUR_DIRECTION;
    unsigned Opc = HasRC ? X86::TOP1PStrrb : X86::TOP1PStrr;
    if (HasRC)
      MI.getOperand(4).setImm(Rnd & X86::STATIC_ROUNDING::TO_ZERO);
    else
      MI.removeOperand(4);
    MI.setDesc(TII->get(Opc));
    MI.tieOperands(0, 1);
    return true;
  }
  case X86::PTILEMOVCOLtriV:
  case X86::PTILEMOVROWtriV:
  case X86::PTILEMOVCOLtreV:
  case X86::PTILEMOVROWtreV: {
    MI.untieRegOperand(3);
    for (unsigned i = 2; i > 0; --i)
      MI.removeOperand(i);
    unsigned Opc;
    switch (Opcode) {
    default:
      llvm_unreachable("Unexpected ACE tile move opcode");
    case X86::PTILEMOVCOLtriV:
      Opc = X86::TILEMOVCOLtri;
      break;
    case X86::PTILEMOVROWtriV:
      Opc = X86::TILEMOVROWtri;
      break;
    case X86::PTILEMOVCOLtreV:
      Opc = X86::TILEMOVCOLtre;
      break;
    case X86::PTILEMOVROWtreV:
      Opc = X86::TILEMOVROWtre;
      break;
    }
    MI.setDesc(TII->get(Opc));
    MI.tieOperands(0, 1);
    return true;
  }
  case X86::PTILESTOREDV: {
    for (int i = 1; i >= 0; --i)
      MI.removeOperand(i);
    MI.setDesc(TII->get(GET_EGPR_IF_ENABLED(X86::TILESTORED)));
    return true;
  }
#undef GET_EGPR_IF_ENABLED
  case X86::PTILEZEROV:
  case X86::ACE_PTILEZEROV: {
    for (int i = 2; i > 0; --i) // Remove row, col
      MI.removeOperand(i);
    MI.setDesc(TII->get(X86::TILEZERO));
    return true;
  }
  case X86::CALL64pcrel32_RVMARKER:
  case X86::CALL64r_RVMARKER:
  case X86::CALL64m_RVMARKER:
    expandCALL_RVMARKER(MBB, MBBI);
    return true;
  case X86::CALL64r_ImpCall:
    MI.setDesc(TII->get(X86::CALL64r));
    return true;
  case X86::ADD32mi_ND:
  case X86::ADD64mi32_ND:
  case X86::SUB32mi_ND:
  case X86::SUB64mi32_ND:
  case X86::AND32mi_ND:
  case X86::AND64mi32_ND:
  case X86::OR32mi_ND:
  case X86::OR64mi32_ND:
  case X86::XOR32mi_ND:
  case X86::XOR64mi32_ND:
  case X86::ADC32mi_ND:
  case X86::ADC64mi32_ND:
  case X86::SBB32mi_ND:
  case X86::SBB64mi32_ND: {
    // It's possible for an EVEX-encoded legacy instruction to reach the 15-byte
    // instruction length limit: 4 bytes of EVEX prefix + 1 byte of opcode + 1
    // byte of ModRM + 1 byte of SIB + 4 bytes of displacement + 4 bytes of
    // immediate = 15 bytes in total, e.g.
    //
    //  subq    $184, %fs:257(%rbx, %rcx), %rax
    //
    // In such a case, no additional (ADSIZE or segment override) prefix can be
    // used. To resolve the issue, we split the “long” instruction into 2
    // instructions:
    //
    //  movq %fs:257(%rbx, %rcx)，%rax
    //  subq $184, %rax
    //
    //  Therefore we consider the OPmi_ND to be a pseudo instruction to some
    //  extent.
    const MachineOperand &ImmOp =
        MI.getOperand(MI.getNumExplicitOperands() - 1);
    // If the immediate is a expr, conservatively estimate 4 bytes.
    if (ImmOp.isImm() && isInt<8>(ImmOp.getImm()))
      return false;
    int MemOpNo = X86::getFirstAddrOperandIdx(MI);
    const MachineOperand &DispOp = MI.getOperand(MemOpNo + X86::AddrDisp);
    Register Base = MI.getOperand(MemOpNo + X86::AddrBaseReg).getReg();
    // If the displacement is a expr, conservatively estimate 4 bytes.
    if (Base && DispOp.isImm() && isInt<8>(DispOp.getImm()))
      return false;
    // There can only be one of three: SIB, segment override register, ADSIZE
    Register Index = MI.getOperand(MemOpNo + X86::AddrIndexReg).getReg();
    unsigned Count = !!MI.getOperand(MemOpNo + X86::AddrSegmentReg).getReg();
    if (X86II::needSIB(Base, Index, /*In64BitMode=*/true))
      ++Count;
    if (getX86MCRegisterClass(X86::GR32RegClassID).contains(Base) ||
        getX86MCRegisterClass(X86::GR32RegClassID).contains(Index))
      ++Count;
    if (Count < 2)
      return false;
    unsigned Opc, LoadOpc;
    switch (Opcode) {
#define MI_TO_RI(OP)                                                           \
  case X86::OP##32mi_ND:                                                       \
    Opc = X86::OP##32ri;                                                       \
    LoadOpc = X86::MOV32rm;                                                    \
    break;                                                                     \
  case X86::OP##64mi32_ND:                                                     \
    Opc = X86::OP##64ri32;                                                     \
    LoadOpc = X86::MOV64rm;                                                    \
    break;

    default:
      llvm_unreachable("Unexpected Opcode");
      MI_TO_RI(ADD);
      MI_TO_RI(SUB);
      MI_TO_RI(AND);
      MI_TO_RI(OR);
      MI_TO_RI(XOR);
      MI_TO_RI(ADC);
      MI_TO_RI(SBB);
#undef MI_TO_RI
    }
    // Insert OPri.
    Register DestReg = MI.getOperand(0).getReg();
    BuildMI(MBB, std::next(MBBI), DL, TII->get(Opc), DestReg)
        .addReg(DestReg)
        .add(ImmOp);
    // Change OPmi_ND to MOVrm.
    for (unsigned I = MI.getNumImplicitOperands() + 1; I != 0; --I)
      MI.removeOperand(MI.getNumOperands() - 1);
    MI.setDesc(TII->get(LoadOpc));
    return true;
  }
  }
  llvm_unreachable("Previous switch has a fallthrough?");
}

// This function creates additional block for storing varargs guarded
// registers. It adds check for %al into entry block, to skip
// GuardedRegsBlk if xmm registers should not be stored.
//
//     EntryBlk[VAStartPseudoInstr]     EntryBlk
//        |                              |     .
//        |                              |        .
//        |                              |   GuardedRegsBlk
//        |                      =>      |        .
//        |                              |     .
//        |                             TailBlk
//        |                              |
//        |                              |
//
void X86ExpandPseudoImpl::expandVastartSaveXmmRegs(
    MachineBasicBlock *EntryBlk,
    MachineBasicBlock::iterator VAStartPseudoInstr) const {
  assert(VAStartPseudoInstr->getOpcode() == X86::VASTART_SAVE_XMM_REGS);

  MachineFunction *Func = EntryBlk->getParent();
  const TargetInstrInfo *TII = STI->getInstrInfo();
  const DebugLoc &DL = VAStartPseudoInstr->getDebugLoc();
  Register CountReg = VAStartPseudoInstr->getOperand(0).getReg();

  // Calculate liveins for newly created blocks.
  LivePhysRegs LiveRegs(*STI->getRegisterInfo());
  SmallVector<std::pair<MCPhysReg, const MachineOperand *>, 8> Clobbers;

  LiveRegs.addLiveIns(*EntryBlk);
  for (MachineInstr &MI : EntryBlk->instrs()) {
    if (MI.getOpcode() == VAStartPseudoInstr->getOpcode())
      break;

    LiveRegs.stepForward(MI, Clobbers);
  }

  // Create the new basic blocks. One block contains all the XMM stores,
  // and another block is the final destination regardless of whether any
  // stores were performed.
  const BasicBlock *LLVMBlk = EntryBlk->getBasicBlock();
  MachineFunction::iterator EntryBlkIter = ++EntryBlk->getIterator();
  MachineBasicBlock *GuardedRegsBlk = Func->CreateMachineBasicBlock(LLVMBlk);
  MachineBasicBlock *TailBlk = Func->CreateMachineBasicBlock(LLVMBlk);
  Func->insert(EntryBlkIter, GuardedRegsBlk);
  Func->insert(EntryBlkIter, TailBlk);

  // Transfer the remainder of EntryBlk and its successor edges to TailBlk.
  TailBlk->splice(TailBlk->begin(), EntryBlk,
                  std::next(MachineBasicBlock::iterator(VAStartPseudoInstr)),
                  EntryBlk->end());
  TailBlk->transferSuccessorsAndUpdatePHIs(EntryBlk);

  uint64_t FrameOffset = VAStartPseudoInstr->getOperand(4).getImm();
  uint64_t VarArgsRegsOffset = VAStartPseudoInstr->getOperand(6).getImm();

  // TODO: add support for YMM and ZMM here.
  unsigned MOVOpc = STI->hasAVX() ? X86::VMOVAPSmr : X86::MOVAPSmr;

  // In the XMM save block, save all the XMM argument registers.
  for (int64_t OpndIdx = 7, RegIdx = 0;
       OpndIdx < VAStartPseudoInstr->getNumOperands() - 1;
       OpndIdx++, RegIdx++) {
    auto NewMI = BuildMI(GuardedRegsBlk, DL, TII->get(MOVOpc));
    for (int i = 0; i < X86::AddrNumOperands; ++i) {
      if (i == X86::AddrDisp)
        NewMI.addImm(FrameOffset + VarArgsRegsOffset + RegIdx * 16);
      else
        NewMI.add(VAStartPseudoInstr->getOperand(i + 1));
    }
    NewMI.addReg(VAStartPseudoInstr->getOperand(OpndIdx).getReg());
    assert(VAStartPseudoInstr->getOperand(OpndIdx).getReg().isPhysical());
  }

  // The original block will now fall through to the GuardedRegsBlk.
  EntryBlk->addSuccessor(GuardedRegsBlk);
  // The GuardedRegsBlk will fall through to the TailBlk.
  GuardedRegsBlk->addSuccessor(TailBlk);

  if (!STI->isCallingConvWin64(Func->getFunction().getCallingConv())) {
    // If %al is 0, branch around the XMM save block.
    BuildMI(EntryBlk, DL, TII->get(X86::TEST8rr))
        .addReg(CountReg)
        .addReg(CountReg);
    BuildMI(EntryBlk, DL, TII->get(X86::JCC_1))
        .addMBB(TailBlk)
        .addImm(X86::COND_E);
    EntryBlk->addSuccessor(TailBlk);
  }

  // Add liveins to the created block.
  addLiveIns(*GuardedRegsBlk, LiveRegs);
  addLiveIns(*TailBlk, LiveRegs);

  // Delete the pseudo.
  VAStartPseudoInstr->eraseFromParent();
}

/// Expand all pseudo instructions contained in \p MBB.
/// \returns true if any expansion occurred for \p MBB.
bool X86ExpandPseudoImpl::expandMBB(MachineBasicBlock &MBB) {
  bool Modified = false;

  // MBBI may be invalidated by the expansion.
  MachineBasicBlock::iterator MBBI = MBB.begin(), E = MBB.end();
  while (MBBI != E) {
    MachineBasicBlock::iterator NMBBI = std::next(MBBI);
    Modified |= expandMI(MBB, MBBI);
    MBBI = NMBBI;
  }

  return Modified;
}

bool X86ExpandPseudoImpl::expandPseudosWhichAffectControlFlow(
    MachineFunction &MF) {
  // Currently pseudo which affects control flow is only
  // X86::VASTART_SAVE_XMM_REGS. It is created in the entry block, but the
  // prologue can split that block, e.g. for an inline stack probe loop.
  if (!X86FI->getHasVAStartSaveXMMRegs())
    return false;

  for (MachineBasicBlock &MBB : MF) {
    for (MachineInstr &Instr : MBB.instrs()) {
      if (Instr.getOpcode() == X86::VASTART_SAVE_XMM_REGS) {
        expandVastartSaveXmmRegs(&MBB, Instr);
        CFGChanged = true;
        return true;
      }
    }
  }

  return false;
}

bool X86ExpandPseudoImpl::runOnMachineFunction(MachineFunction &MF) {
  STI = &MF.getSubtarget<X86Subtarget>();
  TII = STI->getInstrInfo();
  TRI = STI->getRegisterInfo();
  X86FI = MF.getInfo<X86MachineFunctionInfo>();
  X86FL = STI->getFrameLowering();

  bool Modified = expandPseudosWhichAffectControlFlow(MF);

  // Clang accepts only an empty C body for this foreign-entry leaf. Naked
  // codegen omits the usual IR return from the resulting machine function, so
  // materialize the ABI return as a target instruction here instead.
  if (MF.getFunction().hasFnAttribute("x86-far-return32")) {
    if (MF.size() != 1)
      report_fatal_error("x86-far-return32 function must have one block");
    MachineBasicBlock &Entry = MF.front();
    for (const MachineInstr &MI : Entry)
      if (!MI.isDebugInstr())
        report_fatal_error("x86-far-return32 function body must be empty");
    BuildMI(Entry, Entry.end(), DebugLoc(), TII->get(X86::LRET32));
    Modified = true;
  }

  for (MachineBasicBlock &MBB : MF)
    Modified |= expandMBB(MBB);
  return Modified;
}

/// Returns an instance of the pseudo instruction expansion pass.
FunctionPass *llvm::createX86ExpandPseudoLegacyPass() {
  return new X86ExpandPseudoLegacy();
}

bool X86ExpandPseudoLegacy::runOnMachineFunction(MachineFunction &MF) {
  X86ExpandPseudoImpl Impl;
  return Impl.runOnMachineFunction(MF);
}

PreservedAnalyses
X86ExpandPseudoPass::run(MachineFunction &MF,
                         MachineFunctionAnalysisManager &MFAM) {
  X86ExpandPseudoImpl Impl;
  bool Changed = Impl.runOnMachineFunction(MF);
  if (!Changed)
    return PreservedAnalyses::all();

  PreservedAnalyses PA = getMachineFunctionPassPreservedAnalyses();
  // TODO: We should propagate this info directly once we are done with NewPM
  // transition.
  if (!Impl.CFGChanged)
    PA.preserveSet<CFGAnalyses>();
  return PA;
}
