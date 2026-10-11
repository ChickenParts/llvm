//===- VAXInstrInfo.cpp - VAX Instruction Information ------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "VAXInstrInfo.h"
#include "VAXSubtarget.h"
#include "llvm/CodeGen/MachineInstrBuilder.h"
#include "llvm/CodeGen/MachineFrameInfo.h"
#include "llvm/CodeGen/MachineRegisterInfo.h"

using namespace llvm;

#define GET_INSTRINFO_CTOR_DTOR
#include "VAXGenInstrInfo.inc"

VAXInstrInfo::VAXInstrInfo(const VAXSubtarget &STI)
    : VAXGenInstrInfo(STI, RegisterInfo, VAX::ADJCALLSTACKDOWN,
                      VAX::ADJCALLSTACKUP),
      RegisterInfo() {}

void VAXInstrInfo::copyPhysReg(MachineBasicBlock &MBB,
                               MachineBasicBlock::iterator Position,
                               const DebugLoc &DL, Register DestReg,
                               Register SrcReg, bool KillSrc, bool,
                               bool) const {
  // SP copies model the DYNAMIC_STACKALLOC update: SP is reserved and cannot
  // be allocated, so lower SP<->GPR moves through the flags-preserving INSV
  // family rather than unreachable GPR-only copies.
  if (DestReg == VAX::SP) {
    BuildMI(MBB, Position, DL, get(VAX::INSVrrSP), DestReg)
        .addReg(SrcReg, getKillRegState(KillSrc))
        .addImm(0)
        .addImm(32);
    return;
  }
  if (SrcReg == VAX::SP) {
    BuildMI(MBB, Position, DL, get(VAX::INSVrr), DestReg)
        .addReg(SrcReg, getKillRegState(KillSrc)).addImm(0).addImm(32);
    return;
  }
  if (!VAX::GPRRegClass.contains(DestReg, SrcReg))
    llvm_unreachable("Impossible reg-to-reg copy");
  BuildMI(MBB, Position, DL, get(VAX::INSVrr), DestReg)
      .addReg(SrcReg, getKillRegState(KillSrc)).addImm(0).addImm(32);
}

void VAXInstrInfo::storeRegToStackSlot(MachineBasicBlock &MBB,
                                       MachineBasicBlock::iterator Position,
                                       Register SrcReg, bool IsKill, int FI,
                                       const TargetRegisterClass *RC,
                                       Register /*VReg*/,
                                       MachineInstr::MIFlag /*Flags*/) const {
  DebugLoc DL = Position != MBB.end() ? Position->getDebugLoc() : DebugLoc();
  if (!VAX::GPRRegClass.hasSubClassEq(RC))
    llvm_unreachable("Can't store this register to stack slot");
  MachineFunction &MF = *MBB.getParent();
  const MachineFrameInfo &MFI = MF.getFrameInfo();
  MachineMemOperand *MMO = MF.getMachineMemOperand(
      MachinePointerInfo::getFixedStack(MF, FI), MachineMemOperand::MOStore,
      MFI.getObjectSize(FI), MFI.getObjectAlign(FI));
  BuildMI(MBB, Position, DL, get(VAX::SPILL32))
      .addReg(SrcReg, getKillRegState(IsKill))
      .addFrameIndex(FI)
      .addImm(0)
      .addMemOperand(MMO);
}

void VAXInstrInfo::loadRegFromStackSlot(MachineBasicBlock &MBB,
                                        MachineBasicBlock::iterator Position,
                                        Register DestReg, int FI,
                                        const TargetRegisterClass *RC,
                                        Register /*VReg*/, unsigned /*SubReg*/,
                                        MachineInstr::MIFlag /*Flags*/) const {
  DebugLoc DL = Position != MBB.end() ? Position->getDebugLoc() : DebugLoc();
  if (!VAX::GPRRegClass.hasSubClassEq(RC))
    llvm_unreachable("Can't load this register from stack slot");
  MachineFunction &MF = *MBB.getParent();
  const MachineFrameInfo &MFI = MF.getFrameInfo();
  MachineMemOperand *MMO = MF.getMachineMemOperand(
      MachinePointerInfo::getFixedStack(MF, FI), MachineMemOperand::MOLoad,
      MFI.getObjectSize(FI), MFI.getObjectAlign(FI));
  BuildMI(MBB, Position, DL, get(VAX::RELOAD32), DestReg)
      .addFrameIndex(FI)
      .addImm(0)
      .addMemOperand(MMO);
}

bool VAXInstrInfo::expandPostRAPseudo(MachineInstr & /*MI*/) const {
  return false;
}

static unsigned getVAXBranchOpc(unsigned CC) {
  switch (CC) {
  case 7: return VAX::BEQL;
  case 6: return VAX::BNEQ;
  case 14: return VAX::BGTR;
  case 12: return VAX::BGEQ;
  case 15: return VAX::BLEQ;
  case 13: return VAX::BLSS;
  case 5: return VAX::BLSSU;
  case 4: return VAX::BCC;
  case 8: return VAX::BVC;
  case 9: return VAX::BVS;
  default: return VAX::BRB;
  }
}

static unsigned getVAXBranchCC(unsigned Opc) {
  switch (Opc) {
  case VAX::BEQL: return 7;
  case VAX::BNEQ: return 6;
  case VAX::BGTR: return 14;
  case VAX::BGEQ: return 12;
  case VAX::BLEQ: return 15;
  case VAX::BLSS: return 13;
  case VAX::BLSSU: case VAX::BCS: return 5;
  case VAX::BCC: case VAX::BGEQU: return 4;
  case VAX::BVC: return 8;
  case VAX::BVS: return 9;
  default: return ~0u;
  }
}

static unsigned getOppositeVAXCC(unsigned CC) {
  switch (CC) {
  case 7: return 6;
  case 6: return 7;
  case 14: return 15;
  case 15: return 14;
  case 12: return 13;
  case 13: return 12;
  case 5: return 4;
  case 4: return 5;
  case 8: return 9;
  case 9: return 8;
  default: return ~0u;
  }
}

unsigned VAXInstrInfo::getOppositeBranchOpcode(unsigned Opcode) {
  unsigned CC = getVAXBranchCC(Opcode);
  if (CC == ~0u)
    return ~0u;
  unsigned OppositeCC = getOppositeVAXCC(CC);
  return OppositeCC == ~0u ? ~0u : getVAXBranchOpc(OppositeCC);
}

bool VAXInstrInfo::analyzeBranch(MachineBasicBlock &MBB,
                                 MachineBasicBlock *&TBB,
                                 MachineBasicBlock *&FBB,
                                 SmallVectorImpl<MachineOperand> &Cond,
                                 bool AllowModify) const {
  TBB = FBB = nullptr;
  Cond.clear();
  // Scan the actual trailing order: conditional branch, then optional
  // unconditional branch. The last branch alone is not the whole CFG.
  for (const MachineInstr &MI : llvm::reverse(MBB)) {
    if (MI.isDebugInstr())
      continue;
    if (!MI.isTerminator())
      break;
    unsigned Opc = MI.getOpcode();
    if (Opc == VAX::BRB || Opc == VAX::BRW) {
      TBB = MI.getOperand(0).getMBB();
      FBB = nullptr;
      Cond.clear();
      continue;
    }
    unsigned CC = getVAXBranchCC(Opc);
    if (CC == ~0u || !Cond.empty())
      return true;
    FBB = TBB;
    TBB = MI.getOperand(0).getMBB();
    Cond.push_back(MachineOperand::CreateImm(CC));
  }
  return false;
}

unsigned VAXInstrInfo::removeBranch(MachineBasicBlock &MBB,
                                    int *BytesRemoved) const {
  (void)BytesRemoved;
  unsigned Count = 0;
  auto I = MBB.end();
  while (I != MBB.begin()) {
    --I;
    if (I->isDebugInstr())
      continue;
    unsigned Opc = I->getOpcode();
    if (Opc == VAX::BRB || Opc == VAX::BRW || getVAXBranchCC(Opc) != ~0u) {
      I->eraseFromParent();
      I = MBB.end();
      ++Count;
    } else {
      break;
    }
  }
  return Count;
}

unsigned VAXInstrInfo::insertBranch(MachineBasicBlock &MBB,
                                    MachineBasicBlock *TBB,
                                    MachineBasicBlock *FBB,
                                    ArrayRef<MachineOperand> Cond,
                                    const DebugLoc &DL,
                                    int *BytesAdded) const {
  (void)BytesAdded;
  assert(TBB && "insertBranch needs TBB");
  if (Cond.empty()) {
    BuildMI(&MBB, DL, get(VAX::BRB)).addMBB(TBB);
    return 1;
  }
  assert(Cond.size() == 1 && "VAX branch has one CC");
  unsigned Opc = getVAXBranchOpc(Cond[0].getImm());
  BuildMI(&MBB, DL, get(Opc)).addMBB(TBB);
  if (FBB) {
    BuildMI(&MBB, DL, get(VAX::BRB)).addMBB(FBB);
    return 2;
  }
  return 1;
}

bool VAXInstrInfo::reverseBranchCondition(
    SmallVectorImpl<MachineOperand> &Cond) const {
  assert(Cond.size() == 1);
  unsigned Opp = getOppositeVAXCC(Cond[0].getImm());
  if (Opp == ~0u)
    return true;
  Cond[0].setImm(Opp);
  return false;
}
