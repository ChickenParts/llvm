//===-- VAXRegisterInfo.cpp - VAX Register Information ------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "VAXRegisterInfo.h"
#include "VAXInstrInfo.h"
#include "VAXSubtarget.h"
#include "llvm/ADT/BitVector.h"
#include "llvm/CodeGen/MachineFrameInfo.h"
#include "llvm/CodeGen/MachineFunction.h"
#include "llvm/CodeGen/MachineInstrBuilder.h"
#include "llvm/CodeGen/RegisterScavenging.h"

#define GET_REGINFO_TARGET_DESC
#include "VAXGenRegisterInfo.inc"

using namespace llvm;

VAXRegisterInfo::VAXRegisterInfo()
    : VAXGenRegisterInfo(VAX::PC /* RA */) {}

const uint16_t *
VAXRegisterInfo::getCalleeSavedRegs(const MachineFunction * /*MF*/) const {
  return CSR_SaveList;
}

const uint32_t *
VAXRegisterInfo::getCallPreservedMask(const MachineFunction & /*MF*/,
                                      CallingConv::ID /*CC*/) const {
  return CSR_CALL_RegMask;
}

BitVector VAXRegisterInfo::getReservedRegs(const MachineFunction &MF) const {
  BitVector Reserved(getNumRegs());
  Reserved.set(VAX::AP);
  Reserved.set(VAX::FP);
  Reserved.set(VAX::SP);
  Reserved.set(VAX::PC);
  Reserved.set(VAX::PSL);
  if (hasBasePointer(MF))
    Reserved.set(getBaseRegister());
  return Reserved;
}

bool VAXRegisterInfo::requiresRegisterScavenging(
    const MachineFunction & /*MF*/) const {
  return true;
}

bool VAXRegisterInfo::eliminateFrameIndex(MachineBasicBlock::iterator II,
                                          int SPAdj, unsigned FIOperandNum,
                                          RegScavenger *RS) const {
  MachineInstr &MI = *II;
  MachineFunction &MF = *MI.getParent()->getParent();
  int FI = MI.getOperand(FIOperandNum).getIndex();
  Register Base;
  int64_t Offset = MF.getSubtarget().getFrameLowering()
                       ->getFrameIndexReference(MF, FI, Base)
                       .getFixed();
  MachineOperand &Disp = MI.getOperand(FIOperandNum + 1);
  Disp.setImm(Disp.getImm() + Offset);
  MI.getOperand(FIOperandNum).ChangeToRegister(Base, false);
  return false;
}

bool VAXRegisterInfo::hasBasePointer(const MachineFunction &MF) const {
  const MachineFrameInfo &MFI = MF.getFrameInfo();
  return MFI.getMaxAlign() > MF.getSubtarget().getFrameLowering()->getStackAlign();
}

unsigned VAXRegisterInfo::getRARegister() const { return VAX::PC; }

Register
VAXRegisterInfo::getFrameRegister(const MachineFunction & /*MF*/) const {
  return VAX::FP;
}

Register VAXRegisterInfo::getBaseRegister() const { return VAX::R6; }
