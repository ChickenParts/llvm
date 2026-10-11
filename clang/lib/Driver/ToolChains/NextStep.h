//===---- NextStep.h - NeXTSTEP ToolChain Implementation --------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_CLANG_LIB_DRIVER_TOOLCHAINS_NEXTSTEP_H
#define LLVM_CLANG_LIB_DRIVER_TOOLCHAINS_NEXTSTEP_H

#include "Darwin.h"

namespace clang {
namespace driver {

namespace tools {
namespace nextstep {

class LLVM_LIBRARY_VISIBILITY Linker final : public Tool {
public:
  Linker(const ToolChain &TC) : Tool("nextstep::Linker", "linker", TC) {}

  bool hasIntegratedCPP() const override { return false; }
  bool isLinkJob() const override { return true; }

  void ConstructJob(Compilation &C, const JobAction &JA,
                    const InputInfo &Output, const InputInfoList &Inputs,
                    const llvm::opt::ArgList &Args,
                    const char *LinkingOutput) const override;
};

} // namespace nextstep
} // namespace tools

namespace toolchains {

class LLVM_LIBRARY_VISIBILITY NextStep final : public MachO {
public:
  NextStep(const Driver &D, const llvm::Triple &Triple,
           const llvm::opt::ArgList &Args);

  void
  AddClangSystemIncludeArgs(const llvm::opt::ArgList &DriverArgs,
                            llvm::opt::ArgStringList &CC1Args) const override;

  RuntimeLibType GetDefaultRuntimeLibType() const override {
    return ToolChain::RLT_CompilerRT;
  }
  RuntimeLibType
  GetRuntimeLibType(const llvm::opt::ArgList &Args) const override;
  std::string getCompilerRT(const llvm::opt::ArgList &Args, StringRef Component,
                            FileType Type = ToolChain::FT_Static,
                            bool IsFortran = false) const override;

  const char *getDefaultLinker() const override { return "ld64.lld"; }
  bool SupportsProfiling() const override { return true; }

  // The historical SDK predates Apple's Blocks runtime.
  bool IsBlocksDefault() const override { return false; }
  bool hasBlocksRuntime() const override { return false; }

  // NeXTSTEP uses the original fragile Objective-C ABI.
  bool IsObjCNonFragileABIDefault() const override { return false; }
  ObjCRuntime getDefaultObjCRuntime(bool) const override;

  bool isPICDefault() const override { return false; }
  UnwindTableLevel
  getDefaultUnwindTableLevel(const llvm::opt::ArgList &) const override {
    return UnwindTableLevel::None;
  }

protected:
  Tool *buildLinker() const override;
  void
  addClangTargetOptions(const llvm::opt::ArgList &DriverArgs,
                        llvm::opt::ArgStringList &CC1Args, BoundArch BA,
                        Action::OffloadKind DeviceOffloadKind) const override;
};

} // namespace toolchains
} // namespace driver
} // namespace clang

#endif // LLVM_CLANG_LIB_DRIVER_TOOLCHAINS_NEXTSTEP_H
