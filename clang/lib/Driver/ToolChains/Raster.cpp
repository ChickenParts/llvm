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
#include "llvm/Support/VirtualFileSystem.h"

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

  if (const Arg *A = Args.getLastArg(options::OPT_pie, options::OPT_no_pie)) {
    if (A->getOption().matches(options::OPT_pie)) {
      D.Diag(diag::err_drv_unsupported_opt_for_target) << "-pie" << T.str();
      return;
    }
  }

  if (!IsRelocatable && !IsShared && (!NoStartFiles || !NoDefaultLibs) &&
      TC.computeSysRoot().empty()) {
    D.Diag(diag::err_drv_raster_sysroot_required);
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
  if (!IsRelocatable && !IsShared && !NoStartFiles) {
    CmdArgs.push_back("-T");
    CmdArgs.push_back(
        Args.MakeArgString(TC.getSDKFilePath("linker_app_x86_64.ld")));
  }
  if (!IsRelocatable && !IsShared && !NoStartFiles)
    CmdArgs.push_back(
        Args.MakeArgString(TC.getSDKFilePath("start_app_x86_64.o")));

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
  // Discard inherited host paths when there is no SDK, and keep MCXE out
  // of the optional POSIX /usr/lib layout. Compiler-rt's target-specific
  // getLibraryPaths() is independent of these SDK library directories.
  path_list &Paths = getFilePaths();
  Paths.clear();
  const std::string SysRoot = computeSysRoot();
  if (SysRoot.empty())
    return;
  tools::addPathIfExists(D, SysRoot + "/lib", Paths);
  if (!isNativeMCXE())
    tools::addPathIfExists(D, SysRoot + "/usr/lib", Paths);
}

std::string Raster::getSDKFilePath(const char *Name) const {
  for (const auto &Dir : getFilePaths()) {
    llvm::SmallString<128> Path(Dir);
    llvm::sys::path::append(Path, Name);
    if (getVFS().exists(Path))
      return std::string(Path);
  }
  // Keep a missing input rooted in the SDK so LLD diagnoses it there;
  // Driver::GetFilePath would also probe the host resource/install trees.
  llvm::SmallString<128> Path(computeSysRoot());
  llvm::sys::path::append(Path, "lib", Name);
  return std::string(Path);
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
  if (SysRoot.empty())
    return;
  addExternCSystemInclude(DriverArgs, CC1Args, SysRoot + "/include");
  // Native MCXE must not accidentally inherit a POSIX /usr/include tree;
  // only the mlibc environment may use that optional compatibility layout.
  if (!isNativeMCXE())
    addExternCSystemInclude(DriverArgs, CC1Args, SysRoot + "/usr/include");
}

void Raster::addLibCxxIncludePaths(const ArgList &DriverArgs,
                                  ArgStringList &CC1Args) const {
  const std::string SysRoot = computeSysRoot();
  if (SysRoot.empty())
    return;

  auto AddSDKHeaders = [&](StringRef IncludeDir) {
    const std::string Version = detectLibcxxVersion(IncludeDir);
    if (Version.empty())
      return false;
    if (auto TargetDir = getTargetSubDirPath(IncludeDir)) {
      llvm::SmallString<128> Path(*TargetDir);
      llvm::sys::path::append(Path, "c++", Version);
      if (getVFS().exists(Path))
        addSystemInclude(DriverArgs, CC1Args, Path);
    }
    addSystemInclude(DriverArgs, CC1Args, IncludeDir + "/c++/" + Version);
    return true;
  };

  if (AddSDKHeaders(SysRoot + "/include"))
    return;
  if (!isNativeMCXE())
    AddSDKHeaders(SysRoot + "/usr/include");
}

