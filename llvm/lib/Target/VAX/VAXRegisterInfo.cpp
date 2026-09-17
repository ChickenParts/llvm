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
  return CSR_RegMask;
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
                                          int SPAdj,
                                          unsigned FIOperandNum,
                                          RegScavenger *RS) const {
  assert(SPAdj == 0 && "Unexpected");
  MachineInstr &MI = *II;
  MachineFunction &MF = *MI.getParent()->getParent();
  MachineRegisterInfo &MRI = MF.getRegInfo();
  const VAXInstrInfo *TII =
      static_cast<const VAXInstrInfo *>(MF.getSubtarget().getInstrInfo());
  int FI = MI.getOperand(FIOperandNum).getIndex();
  int64_t Offset = MF.getFrameInfo().getObjectOffset(FI);
  Register FrameReg = getFrameRegister(MF);
  DebugLoc DL = MI.getDebugLoc();

  // VAX memory operands are single vaxop operands. Fold (FP + Offset):
  //  - Offset == 0: use the frame register directly.
  //  - Otherwise: materialize FP+Offset into a fresh virtual register with
  //    ADDL3 and reference that (emitter prints register / disp(symbol)
  //    forms as appropriate).
  if (Offset == 0) {
    MI.getOperand(FIOperandNum).ChangeToRegister(FrameReg, /*isDef=*/false);
    return false;
  }
  Register AddrReg = MRI.createVirtualRegister(&VAX::GPRRegClass);
  BuildMI(*MI.getParent(), II, DL, TII->get(VAX::MOVLrr), AddrReg)
      .addReg(FrameReg);
  BuildMI(*MI.getParent(), II, DL, TII->get(VAX::ADDL2ri), AddrReg)
      .addReg(AddrReg)
      .addImm(Offset);
  MI.getOperand(FIOperandNum).ChangeToRegister(AddrReg, /*isDef=*/false);
  return false;
}

bool VAXRegisterInfo::hasBasePointer(const MachineFunction &MF) const {
  const MachineFrameInfo &MFI = MF.getFrameInfo();
  if (hasStackRealignment(MF) && MFI.hasVarSizedObjects())
    return true;
  return false;
}

unsigned VAXRegisterInfo::getRARegister() const { return VAX::PC; }

Register VAXRegisterInfo::getFrameRegister(const MachineFunction & /*MF*/) const {
  return VAX::FP;
}

Register VAXRegisterInfo::getBaseRegister() const { return VAX::R6; }
