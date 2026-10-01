//===---- NextStep.cpp - NeXTSTEP ToolChain Implementation ----*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "NextStep.h"
#include "clang/Basic/ObjCRuntime.h"
#include "clang/Driver/CommonArgs.h"
#include "clang/Driver/Compilation.h"
#include "clang/Driver/Driver.h"
#include "clang/Options/Options.h"
#include "llvm/ADT/SmallString.h"
#include "llvm/ADT/StringRef.h"
#include "llvm/ADT/Twine.h"
#include "llvm/Support/FileSystem.h"
#include "llvm/Support/Path.h"

using namespace llvm::opt;
using llvm::SmallString;
using llvm::StringRef;

namespace clang {
namespace driver {

static SmallString<128> getNextStepSysRoot(const ToolChain &TC,
                                           const ArgList &Args) {
  SmallString<128> SysRoot;
  if (const Arg *A = Args.getLastArg(options::OPT__sysroot_EQ))
    SysRoot = A->getValue();
  else if (const Arg *A = Args.getLastArg(options::OPT_isysroot))
    SysRoot = A->getValue();
  else
    SysRoot = TC.computeSysRoot();
  return SysRoot;
}

static SmallString<128> getNextStepSysrootLibraryDir(StringRef SysRoot,
                                                     bool NeedStartup,
                                                     bool NeedSystemLibrary) {
  SmallString<128> UserLibDir(SysRoot);
  llvm::sys::path::append(UserLibDir, "usr", "lib");
  SmallString<128> RootLibDir(SysRoot);
  llvm::sys::path::append(RootLibDir, "lib");

  // Keep the startup object and default system archive in the same directory.
  auto HasRequiredFiles = [&](StringRef LibDir) {
    SmallString<128> Startup(LibDir);
    llvm::sys::path::append(Startup, "crt0.o");
    SmallString<128> SystemLibrary(LibDir);
    llvm::sys::path::append(SystemLibrary, "libsys_s.a");
    return (!NeedStartup || llvm::sys::fs::exists(Startup)) &&
           (!NeedSystemLibrary || llvm::sys::fs::exists(SystemLibrary));
  };
  if (HasRequiredFiles(UserLibDir))
    return UserLibDir;
  if (HasRequiredFiles(RootLibDir))
    return RootLibDir;

  // Keep the normalized sysroot path in link lines when the SDK files have
  // not been staged yet.
  return UserLibDir;
}

namespace toolchains {

NextStep::NextStep(const Driver &D, const llvm::Triple &Triple,
                   const ArgList &Args)
    : MachO(D, Triple, Args) {
  if (Triple.getArch() != llvm::Triple::m68k)
    D.Diag(diag::err_drv_unsupported_opt_for_target)
        << "-arch" << Triple.getTriple();
}

ObjCRuntime NextStep::getDefaultObjCRuntime(bool isNonFragile) const {
  if (isNonFragile)
    getDriver().Diag(diag::err_drv_unsupported_opt_for_target)
        << "-fobjc-nonfragile-abi" << getTriple().getTriple();

  return ObjCRuntime(ObjCRuntime::FragileMacOSX, llvm::VersionTuple());
}

void NextStep::addClangTargetOptions(
    const ArgList &DriverArgs, ArgStringList &CC1Args, BoundArch BA,
    Action::OffloadKind DeviceOffloadKind) const {
  MachO::addClangTargetOptions(DriverArgs, CC1Args, BA, DeviceOffloadKind);

  // The original NeXTSTEP SDK declares va_end before replacing it with an
  // empty macro. Disable only the library-name builtin so that declaration is
  // accepted; the explicit __builtin_va_end remains available.
  CC1Args.push_back("-fno-builtin-va_end");
}

Tool *NextStep::buildLinker() const {
  return new tools::nextstep::Linker(*this);
}

void NextStep::AddClangSystemIncludeArgs(const ArgList &DriverArgs,
                                         ArgStringList &CC1Args) const {
  const Driver &D = getDriver();
  const bool NoStdInc = DriverArgs.hasArg(options::OPT_nostdinc);
  const bool NoStdlibInc = DriverArgs.hasArg(options::OPT_nostdlibinc);
  const bool NoBuiltinInc = DriverArgs.hasFlag(
      options::OPT_nobuiltininc, options::OPT_ibuiltininc, /*Default=*/false);
  const bool ForceBuiltinInc = DriverArgs.hasFlag(
      options::OPT_ibuiltininc, options::OPT_nobuiltininc, /*Default=*/false);

  // The SDK's C headers define compatibility macros that must take priority
  // over Clang's resource headers (notably stdarg.h's va_end macro).
  if (!NoStdInc && !NoStdlibInc) {
    SmallString<128> SysRoot = getNextStepSysRoot(*this, DriverArgs);
    // A cross build must not fall back to the build host's system headers.
    if (!SysRoot.empty()) {
      llvm::sys::path::append(SysRoot, "usr", "include");
      // NeXTSTEP keeps its ANSI and BSD headers in separate subdirectories.
      const char *IncludeSubdirs[] = {"ansi", "bsd"};
      for (const char *Subdir : IncludeSubdirs) {
        SmallString<128> IncludeDir(SysRoot);
        llvm::sys::path::append(IncludeDir, Subdir);
        if (llvm::sys::fs::is_directory(IncludeDir))
          addExternCSystemInclude(DriverArgs, CC1Args, IncludeDir);
      }
      addExternCSystemInclude(DriverArgs, CC1Args, SysRoot);
    }
  }

  if (!(NoStdInc && !ForceBuiltinInc) && !NoBuiltinInc) {
    SmallString<128> BuiltinInclude(D.ResourceDir);
    llvm::sys::path::append(BuiltinInclude, "include");
    addSystemInclude(DriverArgs, CC1Args, BuiltinInclude);
  }
}

} // namespace toolchains

namespace tools {
namespace nextstep {

void Linker::ConstructJob(Compilation &C, const JobAction &JA,
                          const InputInfo &Output, const InputInfoList &Inputs,
                          const ArgList &Args,
                          const char *LinkingOutput) const {
  const ToolChain &TC = getToolChain();
  const Driver &D = TC.getDriver();
  const llvm::Triple &Triple = TC.getTriple();

  if (const Arg *A =
          Args.getLastArg(options::OPT_dynamic, options::OPT_dynamiclib,
                          options::OPT_shared, options::OPT_bundle)) {
    D.Diag(diag::err_drv_unsupported_opt_for_target)
        << A->getSpelling() << Triple.getTriple();
    return;
  }

  const bool NoStdLib = Args.hasArg(options::OPT_nostdlib);
  const bool NoStartFiles = Args.hasArg(options::OPT_nostartfiles);
  const bool NoDefaultLibs =
      Args.hasArg(options::OPT_nodefaultlibs, options::OPT_nolibc);
  const bool LinkStartFiles = !NoStdLib && !NoStartFiles;
  const bool LinkSystemLibrary = !NoStdLib && !NoDefaultLibs;

  SmallString<128> SysRoot = getNextStepSysRoot(TC, Args);
  if ((LinkStartFiles || LinkSystemLibrary) && SysRoot.empty()) {
    D.Diag(diag::err_drv_nextstep_sysroot_required);
    return;
  }

  SmallString<128> SysrootLibDir;
  if (!SysRoot.empty())
    SysrootLibDir = getNextStepSysrootLibraryDir(SysRoot, LinkStartFiles,
                                                 LinkSystemLibrary);

  ArgStringList CmdArgs;
  CmdArgs.push_back("-static");
  CmdArgs.push_back("-arch");
  CmdArgs.push_back("m68k");

  if (!SysRoot.empty()) {
    CmdArgs.push_back("-syslibroot");
    CmdArgs.push_back(Args.MakeArgString(SysRoot));

    CmdArgs.push_back(Args.MakeArgString(llvm::Twine("-L") + SysrootLibDir));
  }

  if (Output.isFilename()) {
    CmdArgs.push_back("-o");
    CmdArgs.push_back(Output.getFilename());
  }

  if (LinkStartFiles) {
    SmallString<128> Startup(SysrootLibDir);
    llvm::sys::path::append(Startup, "crt0.o");
    CmdArgs.push_back(Args.MakeArgString(Startup));
    // NeXT's startup object exports `start`; that entry point establishes the
    // process environment before calling main. A user-supplied -e or linker
    // option follows this default and can intentionally override it.
    CmdArgs.push_back("-e");
    CmdArgs.push_back("start");
  }

  Args.AddAllArgs(CmdArgs, options::OPT_L);
  Args.addAllArgs(CmdArgs, {options::OPT_d_Flag, options::OPT_s, options::OPT_t,
                            options::OPT_u_Group, options::OPT_Wl_COMMA,
                            options::OPT_Xlinker});
  AddLinkerInputs(TC, Inputs, Args, CmdArgs, JA);

  if (LinkSystemLibrary)
    CmdArgs.push_back("-lsys_s");

  const char *Exec = Args.MakeArgString(TC.GetLinkerPath());
  C.addCommand(std::make_unique<Command>(JA, *this,
                                         ResponseFileSupport::AtFileUTF8(),
                                         Exec, CmdArgs, Inputs, Output));
}

} // namespace nextstep
} // namespace tools

} // namespace driver
} // namespace clang
