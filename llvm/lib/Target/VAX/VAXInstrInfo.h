//===- VAXInstrInfo.h - VAX Instruction Information ---------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_LIB_TARGET_VAX_VAXINSTRINFO_H
#define LLVM_LIB_TARGET_VAX_VAXINSTRINFO_H

#include "VAXRegisterInfo.h"
#include "MCTargetDesc/VAXMCTargetDesc.h"
#include "llvm/CodeGen/TargetInstrInfo.h"

#define GET_INSTRINFO_HEADER
#include "VAXGenInstrInfo.inc"

namespace llvm {

class VAXSubtarget;

class VAXInstrInfo : public VAXGenInstrInfo {
  const VAXRegisterInfo RegisterInfo;

public:
  VAXInstrInfo(const VAXSubtarget &STI);

  const VAXRegisterInfo &getRegisterInfo() const { return RegisterInfo; }

  void copyPhysReg(MachineBasicBlock &MBB, MachineBasicBlock::iterator P,
                   const DebugLoc &DL, Register Dest, Register Src,
                   bool KillSrc, bool RenamableDest = false,
                   bool RenamableSrc = false) const override;

  void storeRegToStackSlot(MachineBasicBlock &MBB,
                           MachineBasicBlock::iterator P, Register Src,
                           bool IsKill, int FI,
                           const TargetRegisterClass *RC, Register VReg,
                           MachineInstr::MIFlag Flags
                             = MachineInstr::NoFlags) const override;

  void loadRegFromStackSlot(MachineBasicBlock &MBB,
                            MachineBasicBlock::iterator P, Register Dest,
                            int FI, const TargetRegisterClass *RC,
                            Register VReg, unsigned SubReg = 0,
                            MachineInstr::MIFlag Flags
                              = MachineInstr::NoFlags) const override;

  bool expandPostRAPseudo(MachineInstr &MI) const override;

  // Return the inverse condition branch opcode, or ~0u for non-conditional
  // VAX branches.
  static unsigned getOppositeBranchOpcode(unsigned Opcode);

  bool analyzeBranch(MachineBasicBlock &MBB, MachineBasicBlock *&TBB,
                     MachineBasicBlock *&FBB,
                     SmallVectorImpl<MachineOperand> &Cond,
                     bool AllowModify) const override;
  unsigned removeBranch(MachineBasicBlock &MBB,
                        int *BytesRemoved = nullptr) const override;
  unsigned insertBranch(MachineBasicBlock &MBB, MachineBasicBlock *TBB,
                        MachineBasicBlock *FBB, ArrayRef<MachineOperand> Cond,
                        const DebugLoc &DL,
                        int *BytesAdded = nullptr) const override;
  bool reverseBranchCondition(
      SmallVectorImpl<MachineOperand> &Cond) const override;
};

} // namespace llvm

#endif // LLVM_LIB_TARGET_VAX_VAXINSTRINFO_H
