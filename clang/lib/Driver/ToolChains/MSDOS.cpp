//===--- MSDOS.cpp - MSDOS ToolChain Implementations -----------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "MSDOS.h"
#include "clang/Driver/CommonArgs.h"
#include "clang/Driver/Compilation.h"
#include "clang/Driver/InputInfo.h"
#include "clang/Options/Options.h"
#include "llvm/Option/ArgList.h"
#include "llvm/Support/Path.h"

using namespace clang::driver;
using namespace clang::driver::toolchains;
using namespace clang::driver::tools;
using namespace clang;
using namespace llvm::opt;

MSDOSToolChain::MSDOSToolChain(const Driver &D, const llvm::Triple &Triple,
                                const ArgList &Args)
    : Generic_ELF(D, Triple, Args) {}

void MSDOSToolChain::addClangTargetOptions(
    const llvm::opt::ArgList &DriverArgs, llvm::opt::ArgStringList &CC1Args, BoundArch BA,
    Action::OffloadKind DeviceOffloadKind) const {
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

  // Add the relocatable inputs.
  AddLinkerInputs(TC, Inputs, Args, CmdArgs, JA);

  // Pass through any extra linker flags.
  Args.AddAllArgs(CmdArgs, options::OPT_Wl_COMMA);
  Args.AddAllArgs(CmdArgs, options::OPT_Xlinker);

  const char *Exec = Args.MakeArgString(LinkerPath);
  C.addCommand(std::make_unique<Command>(JA, *this,
                                          ResponseFileSupport::None(), Exec,
                                          CmdArgs, Inputs, Output));
}
