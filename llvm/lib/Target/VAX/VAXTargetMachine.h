//===-- VAXTargetMachine.h - Define TargetMachine for VAX --- C++ ---===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// This file declares the VAX specific subclass of TargetMachine.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_LIB_TARGET_VAX_VAXTARGETMACHINE_H
#define LLVM_LIB_TARGET_VAX_VAXTARGETMACHINE_H

#include "VAXISelLowering.h"
#include "VAXInstrInfo.h"
#include "VAXSelectionDAGInfo.h"
#include "VAXSubtarget.h"
#include "llvm/CodeGen/CodeGenTargetMachineImpl.h"
#include <optional>

namespace llvm {

class VAXTargetMachine : public CodeGenTargetMachineImpl {
  const VAXOptions &CLOpts;
  VAXSubtarget Subtarget;
  std::unique_ptr<TargetLoweringObjectFile> TLOF;

public:
  VAXTargetMachine(const Target &TheTarget, const Triple &TargetTriple,
                     StringRef Cpu, StringRef FeatureString,
                     const TargetOptions &Options,
                     std::optional<Reloc::Model> RM,
                     std::optional<CodeModel::Model> CodeModel,
                     CodeGenOptLevel OptLevel, bool JIT);

  const VAXSubtarget *
  getSubtargetImpl(const llvm::Function & /*Fn*/) const override {
    return &Subtarget;
  }

  TargetTransformInfo getTargetTransformInfo(const Function &F) const override;

  // LLVM address spaces share the flat VAX pointer representation.
  bool isNoopAddrSpaceCast(const DataLayout &DL, unsigned SrcAS,
                           unsigned DestAS) const override {
    return true;
  }

  const VAXOptions &getCLOpts() const { return CLOpts; }

  // Pass Pipeline Configuration
  TargetPassConfig *createPassConfig(PassManagerBase &pass_manager) override;

  TargetLoweringObjectFile *getObjFileLowering() const override {
    return TLOF.get();
  }

  MachineFunctionInfo *
  createMachineFunctionInfo(BumpPtrAllocator &Allocator, const Function &F,
                            const TargetSubtargetInfo *STI) const override;

  void registerPassBuilderCallbacks(PassBuilder &PB) override {}

  bool shouldDefaultToNewPM() const override { return false; }
};
} // namespace llvm

#endif // LLVM_LIB_TARGET_VAX_VAXTARGETMACHINE_H
