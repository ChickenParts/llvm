//===-- VAXFrameLowering.cpp - VAX Frame Information ------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
// CALLS builds the hardware frame and restores it on RET. Locals use FP
// unless their alignment requires a separate, aligned frame base.
//===----------------------------------------------------------------------===//

#include "VAXFrameLowering.h"

#include "VAXInstrInfo.h"
#include "VAXSubtarget.h"
#include "llvm/CodeGen/MachineFrameInfo.h"
#include "llvm/CodeGen/MachineFunction.h"
#include "llvm/CodeGen/MachineInstrBuilder.h"

using namespace llvm;

void VAXFrameLowering::determineFrameLayout(MachineFunction &MF) const {
  MachineFrameInfo &MFI = MF.getFrameInfo();
  unsigned FrameSize = MFI.getStackSize();
  unsigned MaxCallFrameSize = MFI.getMaxCallFrameSize();
  if (MFI.hasVarSizedObjects())
    MaxCallFrameSize = alignTo(MaxCallFrameSize, getStackAlign());
  MFI.setMaxCallFrameSize(MaxCallFrameSize);
  FrameSize = alignTo(FrameSize, getStackAlign());
  MFI.setStackSize(FrameSize);
}

void VAXFrameLowering::emitPrologue(MachineFunction &MF,
                                    MachineBasicBlock &MBB) const {
  assert(&MF.front() == &MBB && "Shrink-wrapping not yet supported");
  MachineFrameInfo &MFI = MF.getFrameInfo();
  const VAXInstrInfo &TII = *STI.getInstrInfo();
  auto MBBI = MBB.begin();
  DebugLoc DL;
  determineFrameLayout(MF);
  unsigned StackSize = MFI.getStackSize();
  const VAXRegisterInfo &TRI = *STI.getRegisterInfo();
  if (TRI.hasBasePointer(MF)) {
    const Align Alignment = MFI.getMaxAlign();
    // CALLS guarantees longword alignment. Anchor the locals at SP rounded
    // down, and reserve the maximum rounding gap below the hardware frame.
    // Calls and VLAs can move SP without changing this base or AP/FP.
    BuildMI(MBB, MBBI, DL, TII.get(VAX::BICL3), TRI.getBaseRegister())
        .addImm(Alignment.value() - 1)
        .addReg(VAX::SP)
        .setMIFlag(MachineInstr::FrameSetup);
    StackSize += Alignment.value() - getStackAlign().value();
    MFI.setStackSize(StackSize);
  }
  if (StackSize != 0) {
    // subl2 $StackSize, %sp
    BuildMI(MBB, MBBI, DL, TII.get(VAX::ALLOCSTACK))
        .addImm(StackSize)
        .setMIFlag(MachineInstr::FrameSetup);
  }
}

StackOffset VAXFrameLowering::getFrameIndexReference(const MachineFunction &MF,
                                                    int FI,
                                                    Register &FrameReg) const {
  const MachineFrameInfo &MFI = MF.getFrameInfo();
  if (MFI.isFixedObjectIndex(FI)) {
    // AP points at the argument count; the arguments start one word later.
    FrameReg = VAX::AP;
    return StackOffset::getFixed(MFI.getObjectOffset(FI) + 4);
  }
  const VAXRegisterInfo &TRI = *STI.getRegisterInfo();
  FrameReg = TRI.hasBasePointer(MF) ? TRI.getBaseRegister() : VAX::FP;
  return StackOffset::getFixed(MFI.getObjectOffset(FI));
}

MachineBasicBlock::iterator VAXFrameLowering::eliminateCallFramePseudoInstr(
    MachineFunction &MF, MachineBasicBlock &MBB,
    MachineBasicBlock::iterator I) const {
  if (I->getOpcode() == VAX::ADJCALLSTACKDOWN) {
    int64_t Size = I->getOperand(0).getImm();
    if (Size)
      BuildMI(MBB, I, I->getDebugLoc(),
              STI.getInstrInfo()->get(VAX::ALLOCSTACK))
          .addImm(Size);
  }
  // RET in the callee removes all outgoing longwords after CALLS.
  return MBB.erase(I);
}

void VAXFrameLowering::emitEpilogue(MachineFunction & /*MF*/,
                                    MachineBasicBlock &MBB) const {
  // RET restores the CALLS frame in hardware; nothing to emit here.
  (void)MBB;
}

void VAXFrameLowering::determineCalleeSaves(MachineFunction &MF,
                                            BitVector &SavedRegs,
                                            RegScavenger *RS) const {
  TargetFrameLowering::determineCalleeSaves(MF, SavedRegs, RS);
}
