//===--- ChickenOS.cpp - ChickenOS ToolChain Implementations ----*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "ChickenOS.h"
#include "clang/Config/config.h"
#include "clang/Driver/CommonArgs.h"
#include "clang/Driver/Compilation.h"
#include "clang/Driver/Driver.h"
#include "clang/Driver/SanitizerArgs.h"
#include "clang/Options/Options.h"
#include "llvm/Option/ArgList.h"
#include "llvm/Support/Path.h"
#include "llvm/Support/VirtualFileSystem.h"

using namespace clang::driver;
using namespace clang::driver::toolchains;
using namespace clang;
using namespace llvm::opt;

using tools::addPathIfExists;

//===----------------------------------------------------------------------===//
// The -mlibc link.
//===----------------------------------------------------------------------===//

void tools::chickenos::Linker::ConstructJob(Compilation &C, const JobAction &JA,
                                            const InputInfo &Output,
                                            const InputInfoList &Inputs,
                                            const ArgList &Args,
                                            const char *LinkingOutput) const {
  const auto &TC = static_cast<const toolchains::ChickenOS &>(getToolChain());
  const Driver &D = TC.getDriver();
  const llvm::Triple &T = TC.getTriple();
  const bool IsShared = Args.hasArg(options::OPT_shared);
  const bool IsStaticPIE = Args.hasArg(options::OPT_static_pie);
  const bool IsStatic = Args.hasArg(options::OPT_static) && !IsStaticPIE;
  ArgStringList CmdArgs;

  if (!D.SysRoot.empty())
    CmdArgs.push_back(Args.MakeArgString("--sysroot=" + D.SysRoot));

  if (const char *Emulation = tools::getLDMOption(T, Args)) {
    CmdArgs.push_back("-m");
    CmdArgs.push_back(Emulation);
  }

  if (IsShared)
    CmdArgs.push_back("-shared");

  if (IsStaticPIE) {
    CmdArgs.push_back("-static");
    CmdArgs.push_back("-pie");
    CmdArgs.push_back("--no-dynamic-linker");
    CmdArgs.push_back("-z");
    CmdArgs.push_back("text");
  } else if (IsStatic) {
    CmdArgs.push_back("-static");
  } else if (!Args.hasArg(options::OPT_r)) {
    if (Args.hasArg(options::OPT_rdynamic))
      CmdArgs.push_back("-export-dynamic");
    if (!IsShared) {
      Arg *A = Args.getLastArg(options::OPT_pie, options::OPT_no_pie);
      if (A ? A->getOption().matches(options::OPT_pie) : TC.isPIEDefault(Args))
        CmdArgs.push_back("-pie");
      CmdArgs.push_back("-dynamic-linker");
      CmdArgs.push_back(Args.MakeArgString(TC.getDynamicLinker(Args)));
    }
  }

  CmdArgs.push_back("--eh-frame-hdr");

  assert((Output.isFilename() || Output.isNothing()) && "Invalid output.");
  if (Output.isFilename()) {
    CmdArgs.push_back("-o");
    CmdArgs.push_back(Output.getFilename());
  }

  const bool HasNoStdLib = Args.hasArg(options::OPT_nostdlib, options::OPT_r);
  const bool HasNoStartFiles = Args.hasArg(options::OPT_nostartfiles);
  const bool HasNoDefaultLibs = Args.hasArg(options::OPT_nodefaultlibs);
  const bool HasNoLibC = Args.hasArg(options::OPT_nolibc);
  const bool HasNoStdLibXX = Args.hasArg(options::OPT_nostdlibxx);

  const bool LinkStartFiles = !HasNoStartFiles && !HasNoStdLib;
  const bool LinkRuntime = !HasNoDefaultLibs && !HasNoStdLib;
  const bool LinkLibC = !HasNoLibC && !HasNoStdLib && !HasNoDefaultLibs;
  const bool LinkLibCXX =
      D.CCCIsCXX() && !HasNoStdLibXX && !HasNoStdLib && !HasNoDefaultLibs;

  // mlibc's start files: crt1.o (the entry point, not for a shared object)
  // and crti.o first, crtn.o last.  No crtbegin/crtend: mlibc runs
  // .init_array itself.
  if (LinkStartFiles) {
    if (!IsShared)
      CmdArgs.push_back(Args.MakeArgString(TC.GetFilePath("crt1.o")));
    CmdArgs.push_back(Args.MakeArgString(TC.GetFilePath("crti.o")));
  }

  Args.addAllArgs(CmdArgs, {options::OPT_L, options::OPT_u});
  TC.AddFilePathLibArgs(Args, CmdArgs);

  if (auto LTO = TC.getLTOMode(Args); LTO != LTOK_None)
    addLTOOptions(TC, Args, CmdArgs, Output, Inputs, LTO == LTOK_Thin);

  Args.addAllArgs(CmdArgs, {options::OPT_T_Group, options::OPT_s,
                            options::OPT_t, options::OPT_r});

  addLinkerCompressDebugSectionsOption(TC, Args, CmdArgs);

  AddLinkerInputs(TC, Inputs, Args, CmdArgs, JA);

  // The profile runtime needs the system libraries that follow it.
  TC.addProfileRTLibs(Args, CmdArgs);

  if (LinkLibCXX) {
    bool OnlyLibstdcxxStatic = Args.hasArg(options::OPT_static_libstdcxx) &&
                               !IsStatic && !IsStaticPIE;
    if (OnlyLibstdcxxStatic)
      CmdArgs.push_back("-Bstatic");
    TC.AddCXXStdlibLibArgs(Args, CmdArgs);
    if (OnlyLibstdcxxStatic)
      CmdArgs.push_back("-Bdynamic");
  }
  Args.ClaimAllArgs(options::OPT_stdlib_EQ);

  if (LinkLibC)
    CmdArgs.push_back("-lc");

  // After libc: libc itself calls the compiler-rt builtins (64-bit division,
  // soft float on m68k).
  if (LinkRuntime)
    AddRunTimeLibs(TC, D, CmdArgs, Args);

  if (LinkStartFiles)
    CmdArgs.push_back(Args.MakeArgString(TC.GetFilePath("crtn.o")));

  const char *Exec = Args.MakeArgString(TC.GetLinkerPath());
  C.addCommand(std::make_unique<Command>(JA, *this,
                                         ResponseFileSupport::AtFileCurCP(),
                                         Exec, CmdArgs, Inputs, Output));
}

//===----------------------------------------------------------------------===//
// The toolchain.
//===----------------------------------------------------------------------===//

std::string ChickenOS::getMultiarchTriple(const Driver &D,
                                          const llvm::Triple &TargetTriple,
                                          StringRef SysRoot) const {
  // Only the glibc userland lays libraries out by multiarch directory.
  if (!TargetTriple.isOSGlibc())
    return "";
  return (TargetTriple.getArchName() + "-chickenos-" +
          TargetTriple.getEnvironmentName())
      .str();
}

static StringRef getOSLibDir(const llvm::Triple &Triple) {
  if (Triple.getArch() == llvm::Triple::x86 || Triple.isPPC32() ||
      Triple.getArch() == llvm::Triple::riscv32)
    return "lib32";
  return Triple.isArch32Bit() ? "lib" : "lib64";
}

ChickenOS::ChickenOS(const Driver &D, const llvm::Triple &Triple,
                     const ArgList &Args)
    : Generic_ELF(D, Triple, Args) {
  std::string SysRoot = computeSysRoot();
  path_list &Paths = getFilePaths();

  if (!isGlibc()) {
    // mlibc: one fixed layout, nothing probed.
    addPathIfExists(D, concat(SysRoot, "/usr/lib"), Paths);
    addPathIfExists(D, concat(SysRoot, "/lib"), Paths);
    return;
  }

  // glibc + libstdc++: find the GCC installation the ports toolchain built.
  GCCInstallation.init(Triple, Args);
  Multilibs = GCCInstallation.getMultilibs();
  SelectedMultilibs.assign({GCCInstallation.getMultilib()});

  Generic_GCC::PushPPaths(getProgramPaths());

#ifdef ENABLE_LINKER_BUILD_ID
  ExtraOpts.push_back("--build-id");
#endif

  const std::string OSLibDir = std::string(getOSLibDir(Triple));
  const std::string MultiarchTriple = getMultiarchTriple(D, Triple, SysRoot);

  Generic_GCC::AddMultilibPaths(D, SysRoot, OSLibDir, MultiarchTriple, Paths);

  addPathIfExists(D, concat(SysRoot, "/lib", MultiarchTriple), Paths);
  addPathIfExists(D, concat(SysRoot, "/lib/..", OSLibDir), Paths);
  addPathIfExists(D, concat(SysRoot, "/usr/lib", MultiarchTriple), Paths);
  addPathIfExists(D, concat(SysRoot, "/usr", OSLibDir), Paths);

  Generic_GCC::AddMultiarchPaths(D, SysRoot, OSLibDir, Paths);

  addPathIfExists(D, concat(SysRoot, "/lib"), Paths);
  addPathIfExists(D, concat(SysRoot, "/usr/lib"), Paths);
}

Tool *ChickenOS::buildLinker() const {
  if (isGlibc())
    return new tools::gnutools::Linker(*this);
  return new tools::chickenos::Linker(*this);
}

std::string ChickenOS::getCompilerRT(const ArgList &Args, StringRef Component,
                                      FileType Type, bool IsFortran) const {
  std::string Path = ToolChain::getCompilerRT(Args, Component, Type, IsFortran);
  if (getArch() != llvm::Triple::vax || isGlibc() || Component != "builtins" ||
      Type != FT_Static || IsFortran || getVFS().exists(Path))
    return Path;

  // ChickenOS mlibc and freestanding VAX use the same compiler-rt builtins ABI.
  SmallString<128> BareMetalPath(getDriver().ResourceDir);
  llvm::sys::path::append(BareMetalPath, "lib", "vax-unknown-none-elf",
                          "libclang_rt.builtins.a");
  return getVFS().exists(BareMetalPath) ? std::string(BareMetalPath) : Path;
}

Tool *ChickenOS::buildAssembler() const {
  return new tools::gnutools::Assembler(*this);
}

std::string ChickenOS::computeSysRoot() const {
  if (!getDriver().SysRoot.empty())
    return getDriver().SysRoot;
  return std::string();
}

std::string ChickenOS::getDynamicLinker(const ArgList &Args) const {
  // glibc exists for x86_64 only (ports toolchain/glibc).
  if (isGlibc() && getTriple().getArch() == llvm::Triple::x86_64)
    return "/lib64/ld-chickenos-x86-64.so.1";
  // mlibc's interpreter, the same path on every port.
  return "/lib/ld.so";
}

void ChickenOS::AddClangSystemIncludeArgs(const ArgList &DriverArgs,
                                          ArgStringList &CC1Args) const {
  const Driver &D = getDriver();
  std::string SysRoot = computeSysRoot();

  if (DriverArgs.hasArg(options::OPT_nostdinc))
    return;

  if (!DriverArgs.hasArg(options::OPT_nobuiltininc)) {
    SmallString<128> ResourceDirInclude(D.ResourceDir);
    llvm::sys::path::append(ResourceDirInclude, "include");
    addSystemInclude(DriverArgs, CC1Args, ResourceDirInclude);
  }

  if (DriverArgs.hasArg(options::OPT_nostdlibinc))
    return;

  if (!isGlibc()) {
    addExternCSystemInclude(DriverArgs, CC1Args,
                            concat(SysRoot, "/usr/include"));
    return;
  }

  addSystemInclude(DriverArgs, CC1Args, SysRoot + "/usr/local/include");
  AddMultilibIncludeArgs(DriverArgs, CC1Args);

  StringRef CIncludeDirs(C_INCLUDE_DIRS);
  if (CIncludeDirs != "") {
    SmallVector<StringRef, 5> Dirs;
    CIncludeDirs.split(Dirs, ":");
    for (StringRef Dir : Dirs) {
      StringRef Prefix =
          llvm::sys::path::is_absolute(Dir) ? StringRef(SysRoot) : "";
      addExternCSystemInclude(DriverArgs, CC1Args, Prefix + Dir);
    }
    return;
  }

  std::string MultiarchIncludeDir = getMultiarchTriple(D, getTriple(), SysRoot);
  if (!MultiarchIncludeDir.empty())
    addExternCSystemInclude(
        DriverArgs, CC1Args,
        concat(SysRoot, "/usr/include", MultiarchIncludeDir));
  addExternCSystemInclude(DriverArgs, CC1Args, concat(SysRoot, "/include"));
  addExternCSystemInclude(DriverArgs, CC1Args, concat(SysRoot, "/usr/include"));
}

void ChickenOS::addLibStdCxxIncludePaths(const ArgList &DriverArgs,
                                         ArgStringList &CC1Args) const {
  // libstdc++ comes with the GCC installation of the glibc userland.
  if (!GCCInstallation.isValid())
    return;
  addGCCLibStdCxxIncludePaths(DriverArgs, CC1Args);
}

SanitizerMask
ChickenOS::getSupportedSanitizers(BoundArch BA,
                                  Action::OffloadKind DeviceOffloadKind) const {
  SanitizerMask Res = ToolChain::getSupportedSanitizers(BA, DeviceOffloadKind);
  Res |= SanitizerKind::KernelAddress; // the kernel's KASAN
  return Res;
}

void ChickenOS::addExtraOpts(ArgStringList &CmdArgs) const {
  for (const auto &Opt : ExtraOpts)
    CmdArgs.push_back(Opt.c_str());
}
