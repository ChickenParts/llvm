//===-- M68k.h - Top-level interface for M68k representation ----*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
///
/// \file
/// This file contains the entry points for global functions defined in the
/// M68k target library, as used by the LLVM JIT.
///
//===----------------------------------------------------------------------===//

#ifndef LLVM_LIB_TARGET_M68K_M68K_H
#define LLVM_LIB_TARGET_M68K_M68K_H

#include "llvm/CodeGen/MachinePassManager.h"
#include "llvm/CodeGen/SelectionDAGISel.h"

namespace llvm {

class FunctionPass;
class InstructionSelector;
class M68kRegisterBankInfo;
class M68kSubtarget;
class M68kTargetMachine;
class PassRegistry;
class PassBuilder;

/// This pass converts a legalized DAG into a M68k-specific DAG, ready for
/// instruction scheduling.
class M68kISelDAGToDAGPass : public SelectionDAGISelPass {
public:
  M68kISelDAGToDAGPass(M68kTargetMachine &TM);
};

FunctionPass *createM68kISelDagLegacyPass(M68kTargetMachine &TM);

/// Return a Machine IR pass that expands M68k-specific pseudo
/// instructions into a sequence of actual instructions. This pass
/// must run after prologue/epilogue insertion and before lowering
/// the MachineInstr to MC.
class M68kExpandPseudoPass
    : public RequiredPassInfoMixin<M68kExpandPseudoPass> {
public:
  PreservedAnalyses run(MachineFunction &MF,
                        MachineFunctionAnalysisManager &MFAM);

  MachineFunctionProperties getRequiredProperties() const {
    return MachineFunctionProperties().setNoVRegs();
  }
};

FunctionPass *createM68kExpandPseudoLegacyPass();

/// This pass initializes a global base register for PIC on M68k.
class M68kGlobalBaseRegPass
    : public RequiredPassInfoMixin<M68kGlobalBaseRegPass> {
public:
  PreservedAnalyses run(MachineFunction &MF,
                        MachineFunctionAnalysisManager &MFAM);
};

FunctionPass *createM68kGlobalBaseRegLegacyPass();

/// Finds sequential MOVEM instruction and collapse them into a single one. This
/// pass has to be run after all pseudo expansions and prologue/epilogue
/// emission so that all possible MOVEM are already in place.
class M68kCollapseMOVEMPass
    : public RequiredPassInfoMixin<M68kCollapseMOVEMPass> {
public:
  PreservedAnalyses run(MachineFunction &MF,
                        MachineFunctionAnalysisManager &MFAM);
};

FunctionPass *createM68kCollapseMOVEMLegacyPass();

/// Enforces declared f32/f64 types on native-FPU inline-assembly outputs and
/// models FPSR/FPCR dependencies not represented by generic inline assembly.
FunctionPass *createM68kNativeFPUAsmPass();
class M68kNativeFPUAsmPass
    : public RequiredPassInfoMixin<M68kNativeFPUAsmPass> {
public:
  PreservedAnalyses run(MachineFunction &MF,
                        MachineFunctionAnalysisManager &MFAM);
};

/// Orders native-FPU inline assembly with explicit FPSR/FPCR transfers before
/// LLVM IR and SelectionDAG scheduling can move operations across them.
FunctionPass *createM68kNativeFPUAsmEffectsPass(M68kTargetMachine &TM);
void registerM68kNativeFPUAsmEffectsPass(PassBuilder &PB,
                                         M68kTargetMachine &TM);

InstructionSelector *
createM68kInstructionSelector(const M68kTargetMachine &, const M68kSubtarget &,
                              const M68kRegisterBankInfo &);

void initializeM68kAsmPrinterPass(PassRegistry &);
void initializeM68kDAGToDAGISelLegacyPass(PassRegistry &);
void initializeM68kExpandPseudoLegacyPass(PassRegistry &);
void initializeM68kGlobalBaseRegLegacyPass(PassRegistry &);
void initializeM68kCollapseMOVEMLegacyPass(PassRegistry &);
void initializeM68kNativeFPUAsmPass(PassRegistry &);

} // namespace llvm

#endif // LLVM_LIB_TARGET_M68K_M68K_H
