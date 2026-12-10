//===--- ChickenOS.h - ChickenOS ToolChain Implementations ------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// ChickenOS has two userlands, selected by the triple's environment:
//
//   <arch>-unknown-chickenos-mlibc  mlibc, the native userland, on every port.
//                                   A fixed sysroot layout: crt1.o, crti.o,
//                                   crtn.o and libc in /usr/lib, the
//                                   interpreter at /lib/ld.so, compiler-rt for
//                                   the runtime, no GCC installation probed.
//   x86_64-unknown-chickenos-gnu    glibc with GCC's libstdc++ (ports
//                                   toolchain/gcc), found through the usual GCC
//                                   installation detection; the interpreter is
//                                   /lib64/ld-chickenos-x86-64.so.1.
//
// Both link with lld, and the -m emulation carries a _chickenos suffix (m68k:
// the existing m68kchickenos) so lld stamps ELFOSABI_CHICKENOS (42).
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_CLANG_LIB_DRIVER_TOOLCHAINS_CHICKENOS_H
#define LLVM_CLANG_LIB_DRIVER_TOOLCHAINS_CHICKENOS_H

#include "Gnu.h"
#include "clang/Driver/Tool.h"
#include "clang/Driver/ToolChain.h"

namespace clang {
namespace driver {
namespace tools {
namespace chickenos {

/// The -mlibc link: our own crt objects and libc, compiler-rt, no GCC files.
class LLVM_LIBRARY_VISIBILITY Linker final : public Tool {
public:
  Linker(const ToolChain &TC) : Tool("chickenos::Linker", "linker", TC) {}

  bool hasIntegratedCPP() const override { return false; }
  bool isLinkJob() const override { return true; }

  void ConstructJob(Compilation &C, const JobAction &JA,
                    const InputInfo &Output, const InputInfoList &Inputs,
                    const llvm::opt::ArgList &TCArgs,
                    const char *LinkingOutput) const override;
};

} // end namespace chickenos
} // end namespace tools

namespace toolchains {

class LLVM_LIBRARY_VISIBILITY ChickenOS : public Generic_ELF {
public:
  ChickenOS(const Driver &D, const llvm::Triple &Triple,
            const llvm::opt::ArgList &Args);

  /// The glibc userland (-gnu); everything else is mlibc.
  bool isGlibc() const { return getTriple().isOSGlibc(); }

  bool HasNativeLLVMSupport() const override { return true; }

  std::string getMultiarchTriple(const Driver &D,
                                 const llvm::Triple &TargetTriple,
                                 StringRef SysRoot) const override;

  void
  AddClangSystemIncludeArgs(const llvm::opt::ArgList &DriverArgs,
                            llvm::opt::ArgStringList &CC1Args) const override;
  void
  addLibStdCxxIncludePaths(const llvm::opt::ArgList &DriverArgs,
                           llvm::opt::ArgStringList &CC1Args) const override;

  RuntimeLibType GetDefaultRuntimeLibType() const override {
    return isGlibc() ? ToolChain::RLT_Libgcc : ToolChain::RLT_CompilerRT;
  }
  std::string getCompilerRT(const llvm::opt::ArgList &Args,
                            llvm::StringRef Component, FileType Type,
                            bool IsFortran = false) const override;
  CXXStdlibType GetDefaultCXXStdlibType() const override {
    return isGlibc() ? ToolChain::CST_Libstdcxx : ToolChain::CST_Libcxx;
  }
  UnwindLibType GetDefaultUnwindLibType() const override {
    return isGlibc() ? ToolChain::UNW_Libgcc : ToolChain::UNW_None;
  }

  const char *getDefaultLinker() const override { return "ld.lld"; }

  std::string getDynamicLinker(const llvm::opt::ArgList &Args) const override;

  SanitizerMask
  getSupportedSanitizers(BoundArch BA,
                         Action::OffloadKind DeviceOffloadKind) const override;

  std::string computeSysRoot() const override;

  void addExtraOpts(llvm::opt::ArgStringList &CmdArgs) const override;

  std::vector<std::string> ExtraOpts;

protected:
  Tool *buildAssembler() const override;
  Tool *buildLinker() const override;
};

} // end namespace toolchains
} // end namespace driver
} // end namespace clang

#endif // LLVM_CLANG_LIB_DRIVER_TOOLCHAINS_CHICKENOS_H
