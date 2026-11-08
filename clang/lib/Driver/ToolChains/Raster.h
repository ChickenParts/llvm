//===--- Raster.h - Raster OS ToolChain Implementations --------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Raster has two explicitly selected x86_64 userland environments:
//
//   x86_64-unknown-raster-mcxe   Native MCXE/BEAM applications and servers.
//   x86_64-unknown-raster-mlibc  POSIXd + raster-mlibc ELF programs.
//
// Both use ELF and the X86 backend. MCXE executables are linked as ELF
// intermediates and must then be packaged by Raster's separate mcxe_pack.
// The kernel continues using x86_64-unknown-none-elf.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_CLANG_LIB_DRIVER_TOOLCHAINS_RASTER_H
#define LLVM_CLANG_LIB_DRIVER_TOOLCHAINS_RASTER_H

#include "ChickenOS.h"

namespace clang {
namespace driver {
namespace tools {
namespace raster {

/// Link the intermediate ELF consumed by Raster's MCXE bundle packer.
/// This does NOT produce a RIFF/MCXE executable by itself.
class LLVM_LIBRARY_VISIBILITY NativeLinker final : public Tool {
public:
  explicit NativeLinker(const ToolChain &TC)
      : Tool("raster::NativeLinker", "linker", TC) {}

  bool hasIntegratedCPP() const override { return false; }
  bool isLinkJob() const override { return true; }

  void ConstructJob(Compilation &C, const JobAction &JA,
                    const InputInfo &Output, const InputInfoList &Inputs,
                    const llvm::opt::ArgList &Args,
                    const char *LinkingOutput) const override;
};

} // namespace raster
} // namespace tools

namespace toolchains {

/// Reuse the existing mlibc ELF/linker rules from ChickenOS without adopting
/// ChickenOS's OS ABI stamp or its glibc personality. Native Raster output
/// uses a distinct linker and must never pull mlibc's startup or libc in.
class LLVM_LIBRARY_VISIBILITY Raster final : public ChickenOS {
public:
  Raster(const Driver &D, const llvm::Triple &Triple,
         const llvm::opt::ArgList &Args);

  bool isNativeMCXE() const {
    return getTriple().getEnvironment() == llvm::Triple::MCXE;
  }

  bool isPIEDefault(const llvm::opt::ArgList &Args) const override {
    return false; // Raster's existing fixed-address ELF and mlibc smoke.
  }

  void AddClangSystemIncludeArgs(
      const llvm::opt::ArgList &DriverArgs,
      llvm::opt::ArgStringList &CC1Args) const override;

  void addLibCxxIncludePaths(
      const llvm::opt::ArgList &DriverArgs,
      llvm::opt::ArgStringList &CC1Args) const override;

  /// Startup files belong to the selected SDK, never the compiler host.
  std::string getSDKFilePath(const char *Name) const;

  std::string getDynamicLinker(const llvm::opt::ArgList &Args) const override {
    return isNativeMCXE() ? std::string()
                          : ChickenOS::getDynamicLinker(Args);
  }

protected:
  Tool *buildLinker() const override;
};

} // namespace toolchains
} // namespace driver
} // namespace clang

#endif // LLVM_CLANG_LIB_DRIVER_TOOLCHAINS_RASTER_H

