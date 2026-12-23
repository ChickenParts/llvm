//===-- VAXTargetMachine.cpp - Define TargetMachine for VAX ---------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Implements the info about VAX target spec.
//
//===----------------------------------------------------------------------===//

#include "VAXTargetMachine.h"

#include "VAX.h"
#include "VAXMachineFunctionInfo.h"
#include "VAXTargetObjectFile.h"
#include "VAXTargetTransformInfo.h"
#include "TargetInfo/VAXTargetInfo.h"
#include "llvm/Analysis/TargetTransformInfo.h"
#include "llvm/CodeGen/Passes.h"
#include "llvm/CodeGen/TargetPassConfig.h"
#include "llvm/MC/TargetRegistry.h"
#include "llvm/Support/Compiler.h"
#include "llvm/Target/TargetOptions.h"
#include <optional>

using namespace llvm;

extern "C" LLVM_ABI LLVM_EXTERNAL_VISIBILITY void LLVMInitializeVAXTarget() {
  // Register the target.
  RegisterTargetMachine<VAXTargetMachine> registered_target(
      getTheVAXTarget());
  PassRegistry &PR = *PassRegistry::getPassRegistry();
  initializeVAXAsmPrinterPass(PR);
  initializeVAXDAGToDAGISelLegacyPass(PR);
}

static Reloc::Model getEffectiveRelocModel(std::optional<Reloc::Model> RM) {
  return RM.value_or(Reloc::PIC_);
}

VAXTargetMachine::VAXTargetMachine(
    const Target &T, const Triple &TT, StringRef Cpu, StringRef FeatureString,
    const TargetOptions &Options, std::optional<Reloc::Model> RM,
    std::optional<CodeModel::Model> CodeModel, CodeGenOptLevel OptLevel,
    bool JIT)
    : CodeGenTargetMachineImpl(
          T, TT, Cpu, FeatureString, Options,
          getEffectiveRelocModel(RM),
          getEffectiveCodeModel(CodeModel, CodeModel::Medium), OptLevel),
      CLOpts(cl::LibraryOptionsContext::get<VAXOptions>(
          Options.MCOptions.LibraryOptions)),
      Subtarget(TT, Cpu, FeatureString, *this, Options, getCodeModel(),
                OptLevel),
      TLOF(new VAXTargetObjectFile(CLOpts.ssection_threshold)) {
  initAsmInfo();
}

TargetTransformInfo
VAXTargetMachine::getTargetTransformInfo(const Function &F) const {
  return TargetTransformInfo(std::make_unique<VAXTTIImpl>(this, F));
}

MachineFunctionInfo *VAXTargetMachine::createMachineFunctionInfo(
    BumpPtrAllocator &Allocator, const Function &F,
    const TargetSubtargetInfo *STI) const {
  return VAXMachineFunctionInfo::create<VAXMachineFunctionInfo>(Allocator,
                                                                    F, STI);
}

namespace {
// VAX Code Generator Pass Configuration Options.
class VAXPassConfig : public TargetPassConfig {
public:
  VAXPassConfig(VAXTargetMachine &TM, PassManagerBase *PassManager)
      : TargetPassConfig(TM, *PassManager) {}

  VAXTargetMachine &getVAXTargetMachine() const {
    return getTM<VAXTargetMachine>();
  }

  void addIRPasses() override;
  bool addInstSelector() override;
};
} // namespace

TargetPassConfig *
VAXTargetMachine::createPassConfig(PassManagerBase &PassManager) {
  return new VAXPassConfig(*this, &PassManager);
}

void VAXPassConfig::addIRPasses() {
  addPass(createAtomicExpandLegacyPass());

  TargetPassConfig::addIRPasses();
}

// Install an instruction selector pass.
bool VAXPassConfig::addInstSelector() {
  addPass(createVAXISelDagLegacyPass(getVAXTargetMachine()));
  return false;
}
