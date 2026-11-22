//===--- MSDOS.cpp - MSDOS ToolChain Implementations -----------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "MSDOS.h"
#include "clang/Basic/DiagnosticDriver.h"
#include "clang/Driver/CommonArgs.h"
#include "clang/Driver/Compilation.h"
#include "clang/Driver/InputInfo.h"
#include "clang/Options/Options.h"
#include "llvm/ADT/SmallString.h"
#include "llvm/Option/ArgList.h"
#include "llvm/Support/Path.h"
#include "llvm/TargetParser/DJGPP.h"

using namespace clang::driver;
using namespace clang::driver::toolchains;
using namespace clang::driver::tools;
using namespace clang;
using namespace llvm::opt;

MSDOSToolChain::MSDOSToolChain(const Driver &D, const llvm::Triple &Triple,
                                const ArgList &Args)
    : Generic_ELF(D, Triple, Args) {}

std::string MSDOSToolChain::getCompilerRTPath() const {
  if (getTriple().getArch() != llvm::Triple::ia16)
    return ToolChain::getCompilerRTPath();

  llvm::SmallString<128> Path(getDriver().ResourceDir);
  llvm::sys::path::append(Path, "lib", "baremetal");
  return std::string(Path);
}

ToolChain::RuntimeLibType MSDOSToolChain::GetDefaultRuntimeLibType() const {
  if (getTriple().getArch() == llvm::Triple::ia16)
    return ToolChain::RLT_CompilerRT;
  return Generic_ELF::GetDefaultRuntimeLibType();
}

std::string MSDOSToolChain::getCompilerRT(const ArgList &Args,
                                          StringRef Component, FileType Type,
                                          bool IsFortran) const {
  std::string Path = ToolChain::getCompilerRT(Args, Component, Type, IsFortran);
  return adjustIA16CompilerRTPath(*this, Component, Type, IsFortran, Path,
                                 Args);
}

void MSDOSToolChain::addClangTargetOptions(
    const llvm::opt::ArgList &DriverArgs, llvm::opt::ArgStringList &CC1Args, BoundArch BA,
    Action::OffloadKind DeviceOffloadKind) const {
  if (llvm::isDJGPP(getTriple()))
    return;

  // Default to -ffreestanding for DOS targets (no hosted C library).
  if (!DriverArgs.hasArg(options::OPT_ffreestanding,
                         options::OPT_fhosted))
    CC1Args.push_back("-ffreestanding");

  // Default to small memory model if not specified.
  if (!DriverArgs.hasArg(options::OPT_mmemory_model_EQ))
    CC1Args.push_back("-mmemory-model=small");

  // Disable features that require a hosted runtime.
  if (!DriverArgs.hasFlag(options::OPT_fuse_init_array,
                          options::OPT_fno_use_init_array, false))
    CC1Args.push_back("-fno-use-init-array");
  if (!DriverArgs.hasFlag(options::OPT_fuse_cxa_atexit,
                          options::OPT_fno_use_cxa_atexit, false))
    CC1Args.push_back("-fno-use-cxa-atexit");
}

Tool *MSDOSToolChain::buildLinker() const {
  return new tools::MSDOS::Linker(*this);
}

void MSDOS::Linker::ConstructJob(Compilation &C, const JobAction &JA,
                                  const InputInfo &Output,
                                  const InputInfoList &Inputs,
                                  const ArgList &Args,
                                  const char *LinkingOutput) const {
  const ToolChain &TC = getToolChain();
  if (llvm::isDJGPP(TC.getTriple())) {
    TC.getDriver().Diag(diag::err_drv_clang_unsupported)
        << "linking DJGPP executables (use the DJGPP reference linker)";
    return;
  }

  // Use the internal linker (ld.lld).
  std::string LinkerPath = TC.GetLinkerPath();

  ArgStringList CmdArgs;

  // Produce MZ DOS executable format.
  CmdArgs.push_back("--oformat");
  CmdArgs.push_back("mz");

  // IA-16 ELF emulation for the internal linker.
  CmdArgs.push_back("-m");
  CmdArgs.push_back("elf_ia16");

  // Output file.
  CmdArgs.push_back("-o");
  CmdArgs.push_back(Output.getFilename());

  // Add library search paths.
  Args.AddAllArgs(CmdArgs, options::OPT_L);
  TC.AddFilePathLibArgs(Args, CmdArgs);

  if (auto LTO = TC.getLTOMode(Args); LTO != LTOK_None)
    addLTOOptions(TC, Args, CmdArgs, Output, Inputs, LTO == LTOK_Thin);

  // Add the relocatable inputs.
  AddLinkerInputs(TC, Inputs, Args, CmdArgs, JA);

  if (TC.getTriple().getArch() == llvm::Triple::ia16 &&
      !Args.hasArg(options::OPT_nostdlib, options::OPT_nodefaultlibs,
                   options::OPT_r))
    AddRunTimeLibs(TC, TC.getDriver(), CmdArgs, Args);

  const char *Exec = Args.MakeArgString(LinkerPath);
  C.addCommand(std::make_unique<Command>(JA, *this,
                                          ResponseFileSupport::None(), Exec,
                                          CmdArgs, Inputs, Output));
}
