//===-- VAXFrameLowering.cpp - VAX Frame Information ------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
// GNU ELF VAX frame: CALLS builds the frame (saved regs per entry mask,
// AP/FP/SP/PC); the body only needs `subl2 $framesize, %sp` and RET.
// Callee-saved R2-R11 spills are handled via CSR entry-mask bits and
// fixed stack objects; explicit spill code is emitted by the prolog/epilog
// only for the stack allocation itself.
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
  if (StackSize != 0) {
    // subl2 $StackSize, %sp
    BuildMI(MBB, MBBI, DL, TII.get(VAX::ALLOCSTACK))
        .addImm(StackSize)
        .setMIFlag(MachineInstr::FrameSetup);
  }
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
