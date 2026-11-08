//===--- Raster.cpp - Raster OS ToolChain Implementations -----*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "Raster.h"
#include "clang/Basic/DiagnosticDriver.h"
#include "clang/Driver/CommonArgs.h"
#include "clang/Driver/Compilation.h"
#include "clang/Driver/Driver.h"
#include "clang/Options/Options.h"
#include "llvm/ADT/SmallString.h"
#include "llvm/Option/ArgList.h"
#include "llvm/Support/Path.h"

using namespace clang;
using namespace clang::driver;
using namespace clang::driver::toolchains;
using namespace llvm::opt;

void tools::raster::NativeLinker::ConstructJob(
    Compilation &C, const JobAction &JA, const InputInfo &Output,
    const InputInfoList &Inputs, const ArgList &Args,
    const char *LinkingOutput) const {
  const auto &TC = static_cast<const toolchains::Raster &>(getToolChain());
  const Driver &D = TC.getDriver();
  const llvm::Triple &T = TC.getTriple();

  // The native MCXE packaging and runtime have only been qualified for
  // x86_64. Do not silently select a host/Linux linker for another arch.
  if (T.getArch() != llvm::Triple::x86_64) {
    D.Diag(diag::err_drv_unsupported_opt_for_target) << "Raster MCXE link"
                                                     << T.str();
    return;
  }

  const bool IsShared = Args.hasArg(options::OPT_shared);
  const bool IsRelocatable = Args.hasArg(options::OPT_r);
  const bool NoStdLib = Args.hasArg(options::OPT_nostdlib, options::OPT_r);
  const bool NoStartFiles = NoStdLib || Args.hasArg(options::OPT_nostartfiles);
  const bool NoDefaultLibs =
      NoStdLib || Args.hasArg(options::OPT_nodefaultlibs);

  if (Args.hasArg(options::OPT_static_pie)) {
    D.Diag(diag::err_drv_unsupported_opt_for_target) << "-static-pie"
                                                     << T.str();
    return;
  }

  ArgStringList CmdArgs;
  if (!D.SysRoot.empty())
    CmdArgs.push_back(Args.MakeArgString("--sysroot=" + D.SysRoot));

  if (const char *Emulation = tools::getLDMOption(T, Args)) {
    CmdArgs.push_back("-m");
    CmdArgs.push_back(Emulation);
  }

  if (IsRelocatable)
    CmdArgs.push_back("-r");
  else if (IsShared)
    CmdArgs.push_back("-shared");
  else if (Args.hasArg(options::OPT_static))
    CmdArgs.push_back("-static");

  // MCXE's ROM import table is produced by Raster's *separate* mcxe_pack
  // stage from ELF dynamic symbols and relocations. Never request mlibc's
  // /lib/ld.so, or a Linux host loader, for the native personality.
  if (!IsRelocatable)
    CmdArgs.push_back("--no-dynamic-linker");
  CmdArgs.push_back("--build-id=none");
  CmdArgs.push_back("-z");
  CmdArgs.push_back("max-page-size=0x1000");

  if (!Output.isNothing()) {
    assert(Output.isFilename() && "Invalid Raster output.");
    CmdArgs.push_back("-o");
    CmdArgs.push_back(Output.getFilename());
  }

  // The SDK's default native application CRT calls BEAMInit/main/BEAMQuit.
  // Native servers deliberately select their own CRT and linker script via
  // -nostdlib/-nostartfiles instead of requiring a third target triple.
  if (!IsRelocatable && !IsShared && !NoStdLib) {
    CmdArgs.push_back("-T");
    CmdArgs.push_back(
        Args.MakeArgString(TC.GetFilePath("linker_app_x86_64.ld")));
  }
  if (!IsRelocatable && !IsShared && !NoStartFiles)
    CmdArgs.push_back(
        Args.MakeArgString(TC.GetFilePath("start_app_x86_64.o")));

  Args.addAllArgs(CmdArgs, {options::OPT_L, options::OPT_u});
  TC.AddFilePathLibArgs(Args, CmdArgs);

  if (auto LTO = TC.getLTOMode(Args); LTO != LTOK_None)
    addLTOOptions(TC, Args, CmdArgs, Output, Inputs, LTO == LTOK_Thin);
  Args.addAllArgs(CmdArgs, {options::OPT_T_Group, options::OPT_s,
                            options::OPT_t});
  AddLinkerInputs(TC, Inputs, Args, CmdArgs, JA);

  if (!NoDefaultLibs && !IsRelocatable) {
    // Ordinary native applications import the Raster runtime/ROM. ROM itself
    // is built as a shared object and must NOT link against libROM.so.
    if (!IsShared) {
      CmdArgs.push_back("-lservers_runtime");
      CmdArgs.push_back("-lROM");
    }
    AddRunTimeLibs(TC, D, CmdArgs, Args);
  }

  const char *Exec = Args.MakeArgString(TC.GetLinkerPath());
  C.addCommand(std::make_unique<Command>(
      JA, *this, ResponseFileSupport::AtFileCurCP(),
      Exec, CmdArgs, Inputs, Output));
}

Raster::Raster(const Driver &D, const llvm::Triple &Triple,
               const ArgList &Args)
    : ChickenOS(D, Triple, Args) {
  // Unlike ChickenOS's /usr/include-only mlibc profile, Raster's current
  // generated SDK is rooted at <sysroot>/include and <sysroot>/lib.
  // ChickenOS already discovers /lib and /usr/lib without GCC probing.
}

Tool *Raster::buildLinker() const {
  if (isNativeMCXE())
    return new tools::raster::NativeLinker(*this);
  return ChickenOS::buildLinker();
}

void Raster::AddClangSystemIncludeArgs(
    const ArgList &DriverArgs, ArgStringList &CC1Args) const {
  const Driver &D = getDriver();

  if (DriverArgs.hasArg(options::OPT_nostdinc))
    return;

  if (!DriverArgs.hasArg(options::OPT_nobuiltininc)) {
    llvm::SmallString<128> Builtins(D.ResourceDir);
    llvm::sys::path::append(Builtins, "include");
    addSystemInclude(DriverArgs, CC1Args, Builtins);
  }

  if (DriverArgs.hasArg(options::OPT_nostdlibinc))
    return;

  const std::string SysRoot = computeSysRoot();
  addExternCSystemInclude(DriverArgs, CC1Args, SysRoot + "/include");
  // Native MCXE must not accidentally inherit a POSIX /usr/include tree;
  // only the mlibc environment may use that optional compatibility layout.
  if (!isNativeMCXE())
    addExternCSystemInclude(DriverArgs, CC1Args, SysRoot + "/usr/include");
}
