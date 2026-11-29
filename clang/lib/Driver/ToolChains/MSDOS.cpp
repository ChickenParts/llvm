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
#include "llvm/ADT/STLExtras.h"
#include "llvm/ADT/StringSwitch.h"
#include "llvm/Config/llvm-config.h"
#include "llvm/Option/ArgList.h"
#include "llvm/Support/Path.h"
#include "llvm/Support/VirtualFileSystem.h"
#include "llvm/TargetParser/DJGPP.h"

using namespace clang::driver;
using namespace clang::driver::toolchains;
using namespace clang::driver::tools;
using namespace clang;
using namespace llvm::opt;

namespace {
constexpr llvm::StringLiteral DJGPPGCCTriple = "i586-pc-msdosdjgpp";

bool isNativeDOS32(const llvm::Triple &Triple) {
  return Triple.getArch() == llvm::Triple::x86 && !llvm::isDJGPP(Triple);
}

StringRef getDJGPPSDK(const ArgList &Args) {
  return Args.getLastArgValue(options::OPT_gcc_toolchain);
}

std::string getDJGPPGCCRuntimeDir(const ToolChain &TC, StringRef SDK) {
  llvm::SmallString<128> GCCRuntimeRoot(SDK);
  llvm::sys::path::append(GCCRuntimeRoot, "lib", "gcc", DJGPPGCCTriple);
  llvm::SmallString<128> GCCRuntimeDir;
  Generic_GCC::GCCVersion LatestVersion =
      Generic_GCC::GCCVersion::Parse("0.0.0");
  std::error_code EC;
  for (llvm::vfs::directory_iterator
           LI = TC.getVFS().dir_begin(GCCRuntimeRoot, EC),
           LE;
       !EC && LI != LE; LI = LI.increment(EC)) {
    StringRef VersionText = llvm::sys::path::filename(LI->path());
    Generic_GCC::GCCVersion Version =
        Generic_GCC::GCCVersion::Parse(VersionText);
    if (Version.Major < 0 || Version <= LatestVersion)
      continue;
    llvm::SmallString<128> Candidate(LI->path());
    llvm::sys::path::append(Candidate, "libgcc.a");
    if (!TC.getVFS().exists(Candidate))
      continue;
    LatestVersion = Version;
    GCCRuntimeDir = LI->path();
  }
  return GCCRuntimeDir.str().str();
}

void constructDJGPPLinkJob(const Tool &Linker, Compilation &C,
                           const JobAction &JA, const InputInfo &Output,
                           const InputInfoList &Inputs, const ArgList &Args) {
  const ToolChain &TC = Linker.getToolChain();
  const Driver &D = TC.getDriver();
  StringRef SDK = getDJGPPSDK(Args);
  if (SDK.empty()) {
    D.Diag(diag::err_drv_clang_unsupported)
        << "linking DJGPP executables without --gcc-toolchain";
    return;
  }
  const Arg *FuseLD = Args.getLastArg(options::OPT_fuse_ld_EQ);
  bool UseLLD = FuseLD && StringRef(FuseLD->getValue()) == "lld";
  auto reject = [&](const Arg *A) {
    D.Diag(diag::err_drv_unsupported_opt_for_target)
        << A->getAsString(Args) << TC.getTripleString();
  };
  if (const Arg *A = Args.getLastArg(options::OPT_shared, options::OPT_pie,
                                     options::OPT_static_pie, options::OPT_r);
      A) {
    reject(A);
    return;
  }
  if (!UseLLD) {
    if (const Arg *A = Args.getLastArg(options::OPT_ld_path_EQ)) {
      reject(A);
      return;
    }
  }
  if (FuseLD && !UseLLD && StringRef(FuseLD->getValue()) != "bfd") {
    reject(FuseLD);
    return;
  }
  if (const Arg *A = Args.getLastArg(options::OPT_rtlib_EQ);
      A && StringRef(A->getValue()) != "libgcc") {
    reject(A);
    return;
  }
  if (const Arg *A = Args.getLastArg(options::OPT_stdlib_EQ);
      A && StringRef(A->getValue()) != "libstdc++") {
    reject(A);
    return;
  }
  if (TC.getLTOMode(Args) != LTOK_None) {
    D.Diag(diag::err_drv_no_linker_llvm_support) << TC.getTripleString();
    return;
  }

  if (UseLLD) {
    // Native GO32 output contains a DOS MZ prefix. Require the caller to
    // choose a licensed stub explicitly; the COFF writer validates its MZ
    // length before copying it into the executable.
    StringRef Go32Stub;
    bool InvalidGo32Stub = false;
    for (const Arg *A : Args.filtered(options::OPT_Wl_COMMA))
      for (const char *Value : A->getValues()) {
        StringRef LinkerArg(Value);
        if (!LinkerArg.starts_with("--go32-stub"))
          continue;
        if (Go32Stub.empty() && LinkerArg.consume_front("--go32-stub="))
          Go32Stub = LinkerArg;
        else
          InvalidGo32Stub = true;
      }
    if (Go32Stub.empty() || InvalidGo32Stub || !TC.getVFS().exists(Go32Stub)) {
      D.Diag(diag::err_drv_clang_unsupported)
          << "DJGPP LLD linking requires one existing "
             "-Wl,--go32-stub=<path> argument";
      return;
    }

    llvm::SmallString<128> SDKLibDir(SDK);
    llvm::sys::path::append(SDKLibDir, DJGPPGCCTriple, "lib");
    llvm::SmallString<128> CRT0(SDKLibDir);
    llvm::sys::path::append(CRT0, "crt0.o");
    llvm::SmallString<128> LibC(SDKLibDir);
    llvm::sys::path::append(LibC, "libc.a");
    llvm::SmallString<128> LibM(SDKLibDir);
    llvm::sys::path::append(LibM, "libm.a");

    const bool NoStdLib = Args.hasArg(options::OPT_nostdlib);
    const bool NoDefaultLibs =
        NoStdLib || Args.hasArg(options::OPT_nodefaultlibs);
    const bool NoLibC = NoStdLib || Args.hasArg(options::OPT_nodefaultlibs,
                                                options::OPT_nolibc);
    const bool UseCXXRuntime =
        D.CCCIsCXX() && !Args.hasArg(options::OPT_nostdlibxx) && !NoDefaultLibs;
    const bool UseLibs = !NoDefaultLibs;

    if ((!Args.hasArg(options::OPT_nostartfiles) && !NoStdLib &&
         !TC.getVFS().exists(CRT0)) ||
        (UseLibs && !NoLibC && !TC.getVFS().exists(LibC)) ||
        (UseCXXRuntime && !TC.getVFS().exists(LibM))) {
      D.Diag(diag::err_drv_invalid_gcc_install_dir) << SDK;
      return;
    }

    std::string GCCRuntimeDir;
    if (UseLibs) {
      GCCRuntimeDir = getDJGPPGCCRuntimeDir(TC, SDK);
      if (GCCRuntimeDir.empty()) {
        D.Diag(diag::err_drv_invalid_gcc_install_dir) << SDK;
        return;
      }
      llvm::SmallString<128> LibStdCXX(GCCRuntimeDir);
      llvm::sys::path::append(LibStdCXX, "libstdc++.a");
      if (UseCXXRuntime && !TC.getVFS().exists(LibStdCXX)) {
        D.Diag(diag::err_drv_invalid_gcc_install_dir) << SDK;
        return;
      }
    }

    ArgStringList CmdArgs{"-m", "i386go32", "-o", Output.getFilename()};
    Args.AddAllArgs(CmdArgs, options::OPT_L);
    CmdArgs.push_back("-L");
    CmdArgs.push_back(Args.MakeArgString(SDKLibDir));
    if (UseLibs) {
      CmdArgs.push_back("-L");
      CmdArgs.push_back(Args.MakeArgString(GCCRuntimeDir));
    }
    Args.addAllArgs(CmdArgs,
                    {options::OPT_static, options::OPT_no_pie, options::OPT_s,
                     options::OPT_t, options::OPT_u, options::OPT_T});
    if (!Args.hasArg(options::OPT_nostartfiles) && !NoStdLib)
      CmdArgs.push_back(Args.MakeArgString(CRT0));
    for (const InputInfo &Input : Inputs)
      if (types::isLLVMIR(Input.getType())) {
        D.Diag(diag::err_drv_no_linker_llvm_support) << TC.getTripleString();
        return;
      }
    AddLinkerInputs(TC, Inputs, Args, CmdArgs, JA);

    if (UseLibs) {
      if (UseCXXRuntime) {
        llvm::SmallString<128> LibStdCXX(GCCRuntimeDir);
        llvm::sys::path::append(LibStdCXX, "libstdc++.a");
        CmdArgs.push_back(Args.MakeArgString(LibStdCXX));
        CmdArgs.push_back(Args.MakeArgString(LibM));
      }
      llvm::SmallString<128> LibGCC(GCCRuntimeDir);
      llvm::sys::path::append(LibGCC, "libgcc.a");
      CmdArgs.push_back(Args.MakeArgString(LibGCC));
      if (!NoLibC)
        CmdArgs.push_back(Args.MakeArgString(LibC));
      CmdArgs.push_back(Args.MakeArgString(LibGCC));
    }

    C.addCommand(std::make_unique<Command>(
        JA, Linker, ResponseFileSupport::None(),
        Args.MakeArgString(TC.GetLinkerPath()), CmdArgs, Inputs, Output));
    return;
  }

  // Select the reference GCC driver and its binutils from this SDK explicitly.
  // Its specs select crt0, libgcc, libc and the GO32 executable stub.
  llvm::SmallString<128> ToolPath(SDK), BinDir(SDK), LibDir(SDK);
  std::string GCCName =
      (DJGPPGCCTriple + llvm::Twine(D.CCCIsCXX() ? "-g++" : "-gcc")).str();
  llvm::sys::path::append(ToolPath, "bin", GCCName);
  llvm::sys::path::append(BinDir, DJGPPGCCTriple, "bin");
  llvm::sys::path::append(LibDir, DJGPPGCCTriple, "lib");
  auto sdkContains = [&](StringRef Dir, StringRef File) {
    llvm::SmallString<128> Path(Dir);
    llvm::sys::path::append(Path, File);
    return TC.getVFS().exists(Path);
  };
  if (!TC.getVFS().exists(ToolPath) || !sdkContains(BinDir, "ld") ||
      !sdkContains(BinDir, "stubify") || !sdkContains(LibDir, "crt0.o") ||
      !sdkContains(LibDir, "libc.a")) {
    D.Diag(diag::err_drv_invalid_gcc_install_dir) << SDK;
    return;
  }
  BinDir += llvm::sys::path::get_separator();
  ArgStringList CmdArgs{"-B", Args.MakeArgString(BinDir), "-o",
                        Output.getFilename()};
  Args.addAllArgs(CmdArgs, {options::OPT_L, options::OPT_static,
                            options::OPT_no_pie, options::OPT_nostartfiles,
                            options::OPT_nostdlib, options::OPT_nodefaultlibs,
                            options::OPT_nolibc, options::OPT_s, options::OPT_t,
                            options::OPT_u, options::OPT_T});
  for (const InputInfo &Input : Inputs) {
    if (types::isLLVMIR(Input.getType())) {
      D.Diag(diag::err_drv_no_linker_llvm_support) << TC.getTripleString();
      return;
    }
    if (Input.isFilename())
      CmdArgs.push_back(Input.getFilename());
    else
      Input.getInputArg().render(Args, CmdArgs);
  }
  C.addCommand(std::make_unique<Command>(
      JA, Linker, ResponseFileSupport::AtFileCurCP(),
      Args.MakeArgString(ToolPath), CmdArgs, Inputs, Output));
}

bool isDOS32LayoutSymbolDefinition(StringRef Definition) {
  size_t Equal = Definition.find('=');
  if (Equal == StringRef::npos)
    return false;
  StringRef Symbol = Definition.take_front(Equal);
  return Symbol == "__dos32_heap_size" || Symbol == "__dos32_stack_size" ||
         Symbol == "__dos32_mmap_size";
}

void moveDOS32DefsymArgsBeforeScript(ArgStringList &CmdArgs) {
  if (llvm::none_of(CmdArgs,
                    [](const char *Arg) { return StringRef(Arg) == "-T"; }))
    return;

  // LLD applies linker-script PROVIDE() defaults in command-line order.
  // Move the DOS32 layout overrides ahead of dos32.ld so they override
  // its heap, stack, and mmap defaults. Leave unrelated definitions in their
  // original positions relative to other linker arguments.
  ArgStringList DefsymArgs;
  for (size_t I = 0; I < CmdArgs.size();) {
    StringRef Arg(CmdArgs[I]);
    if (Arg == "--defsym" && I + 1 < CmdArgs.size() &&
        isDOS32LayoutSymbolDefinition(CmdArgs[I + 1])) {
      DefsymArgs.push_back(CmdArgs[I]);
      DefsymArgs.push_back(CmdArgs[I + 1]);
      CmdArgs.erase(CmdArgs.begin() + I, CmdArgs.begin() + I + 2);
    } else if (StringRef Definition = Arg;
               Definition.consume_front("--defsym=") &&
               isDOS32LayoutSymbolDefinition(Definition)) {
      DefsymArgs.push_back(CmdArgs[I]);
      CmdArgs.erase(CmdArgs.begin() + I);
    } else {
      ++I;
    }
  }

  if (DefsymArgs.empty())
    return;
  auto Script = llvm::find_if(
      CmdArgs, [](const char *Arg) { return StringRef(Arg) == "-T"; });
  CmdArgs.insert(Script, DefsymArgs.begin(), DefsymArgs.end());
}

void constructNativeDOS32LinkJob(const Tool &Linker, Compilation &C,
                                 const JobAction &JA, const InputInfo &Output,
                                 const InputInfoList &Inputs,
                                 const ArgList &Args) {
  const ToolChain &TC = Linker.getToolChain();
  const Driver &D = TC.getDriver();
  if (const Arg *A =
          Args.getLastArg(options::OPT_shared, options::OPT_pie,
                          options::OPT_static_pie, options::OPT_ld_path_EQ)) {
    D.Diag(diag::err_drv_unsupported_opt_for_target)
        << A->getAsString(Args) << TC.getTripleString();
    return;
  }
  if (const Arg *A = Args.getLastArg(options::OPT_rtlib_EQ);
      A && StringRef(A->getValue()) != "compiler-rt") {
    D.Diag(diag::err_drv_unsupported_opt_for_target)
        << A->getAsString(Args) << TC.getTripleString();
    return;
  }
  if (const Arg *A = Args.getLastArg(options::OPT_fuse_ld_EQ);
      A && StringRef(A->getValue()) != "lld") {
    D.Diag(diag::err_drv_unsupported_opt_for_target)
        << A->getAsString(Args) << TC.getTripleString();
    return;
  }
  if (const Arg *A = Args.getLastArg(options::OPT_stdlib_EQ);
      A && StringRef(A->getValue()) != "libc++") {
    D.Diag(diag::err_drv_unsupported_opt_for_target)
        << A->getAsString(Args) << TC.getTripleString();
    return;
  }

  llvm::SmallString<128> Resource(D.ResourceDir);
  llvm::sys::path::append(Resource, "lib", "dos32");
  ArgStringList CmdArgs{"-m", "elf_i386", "-o", Output.getFilename()};
  auto addRuntimeFile = [&](StringRef Name) {
    llvm::SmallString<128> Path(Resource);
#ifdef LLVM_ON_DOS
    // These archives have short aliases in the native SDK. LLD opens their
    // physical paths directly, outside Clang's header VFS overlays.
    Name = llvm::StringSwitch<StringRef>(Name)
               .Case("libc++.a", "LIBCXX.A")
               .Case("libc++abi.a", "LIBCXXAB.A")
               .Case("libunwind.a", "UNWIND.A")
               .Case("libdos32_runtime.a", "DOS32.A")
               .Case("libclang_rt.builtins-i386.a", "I386.A")
               .Default(Name);
#endif
    llvm::sys::path::append(Path, Name);
    if (!TC.getVFS().exists(Path))
      D.Diag(diag::err_drv_no_such_file) << Path.str();
    CmdArgs.push_back(Args.MakeArgString(Path));
  };

  const bool Relocatable = Args.hasArg(options::OPT_r);
  if (Relocatable) {
    CmdArgs.push_back("-r");
  } else {
    CmdArgs.push_back("--oformat=binary");
    CmdArgs.push_back("--eh-frame-hdr");
    CmdArgs.push_back("--gc-sections");
    CmdArgs.push_back("-T");
    addRuntimeFile("dos32.ld");
    addRuntimeFile("loader.o");
    if (!Args.hasArg(options::OPT_nostdlib, options::OPT_nostartfiles))
      addRuntimeFile("crt0.o");
  }

  Args.AddAllArgs(CmdArgs, options::OPT_L);
  if (auto LTO = TC.getLTOMode(Args); LTO != LTOK_None)
    addLTOOptions(TC, Args, CmdArgs, Output, Inputs, LTO == LTOK_Thin);
  AddLinkerInputs(TC, Inputs, Args, CmdArgs, JA);
  if (!Relocatable)
    moveDOS32DefsymArgsBeforeScript(CmdArgs);
  // Native DOS32 exposes its math functions through the runtime archive.
  // The SDK ships a libm.a linker-script alias for that archive, so -lm can
  // use the ordinary linker search path and retain its input position.
  CmdArgs.push_back("-L");
  CmdArgs.push_back(Args.MakeArgString(Resource));
  if (!Relocatable &&
      !Args.hasArg(options::OPT_nostdlib, options::OPT_nodefaultlibs)) {
    if (TC.ShouldLinkCXXStdlib(Args)) {
      addRuntimeFile("libc++.a");
      addRuntimeFile("libc++abi.a");
      addRuntimeFile("libunwind.a");
    }
    if (!Args.hasArg(options::OPT_nolibc))
      addRuntimeFile("libdos32_runtime.a");
    addRuntimeFile("libclang_rt.builtins-i386.a");
  }

#ifdef LLVM_ON_DOS
  constexpr const char *LinkerName = "lld.exe";
#else
  constexpr const char *LinkerName = "ld.lld";
#endif
  C.addCommand(std::make_unique<Command>(
      JA, Linker, ResponseFileSupport::AtFileCurCP(),
      Args.MakeArgString(TC.GetProgramPath(LinkerName)), CmdArgs, Inputs,
      Output));
}
} // namespace

MSDOSToolChain::MSDOSToolChain(const Driver &D, const llvm::Triple &Triple,
                                const ArgList &Args)
    : Generic_ELF(D, Triple, Args) {}

void MSDOSToolChain::AddClangSystemIncludeArgs(const ArgList &Args,
                                               ArgStringList &CC1Args) const {
  if (isNativeDOS32(getTriple())) {
    if (Args.hasArg(options::OPT_nostdinc))
      return;
    if (!Args.hasArg(options::OPT_nobuiltininc)) {
      llvm::SmallString<128> Include(getDriver().ResourceDir);
      llvm::sys::path::append(Include, "include");
      addSystemInclude(Args, CC1Args, Include);
    }
    if (!Args.hasArg(options::OPT_nostdlibinc)) {
      llvm::SmallString<128> Include(getDriver().ResourceDir);
      llvm::sys::path::append(Include, "lib", "dos32", "include");
      addSystemInclude(Args, CC1Args, Include);
    }
    return;
  }
  if (!llvm::isDJGPP(getTriple()))
    return Generic_ELF::AddClangSystemIncludeArgs(Args, CC1Args);

  StringRef SDK = getDJGPPSDK(Args);
  if (SDK.empty() || Args.hasArg(options::OPT_nostdinc))
    return;
  if (!Args.hasArg(options::OPT_nobuiltininc)) {
    llvm::SmallString<128> Include(getDriver().ResourceDir);
    llvm::sys::path::append(Include, "include");
    addSystemInclude(Args, CC1Args, Include);
  }
  if (!Args.hasArg(options::OPT_nostdlibinc)) {
    llvm::SmallString<128> Include(SDK);
    llvm::sys::path::append(Include, DJGPPGCCTriple, "sys-include");
    if (!getVFS().exists(Include))
      getDriver().Diag(diag::err_drv_invalid_gcc_install_dir) << SDK;
    else
      addSystemInclude(Args, CC1Args, Include);
  }
}

void MSDOSToolChain::AddClangCXXStdlibIncludeArgs(
    const ArgList &Args, ArgStringList &CC1Args) const {
  if (!llvm::isDJGPP(getTriple()) && !isNativeDOS32(getTriple()))
    return Generic_ELF::AddClangCXXStdlibIncludeArgs(Args, CC1Args);

  if (Args.hasArg(options::OPT_nostdinc, options::OPT_nostdlibinc,
                  options::OPT_nostdincxx))
    return;
  if (llvm::isDJGPP(getTriple())) {
    StringRef SDK = getDJGPPSDK(Args);
    if (SDK.empty())
      return;
    std::string GCCRuntimeDir = getDJGPPGCCRuntimeDir(*this, SDK);
    if (GCCRuntimeDir.empty())
      return;

    llvm::SmallString<128> Include(GCCRuntimeDir);
    llvm::sys::path::append(Include, "include", "c++");
    if (!getVFS().exists(Include))
      return;
    addSystemInclude(Args, CC1Args, Include);

    llvm::SmallString<128> TargetInclude(Include);
    llvm::sys::path::append(TargetInclude, DJGPPGCCTriple);
    if (getVFS().exists(TargetInclude))
      addSystemInclude(Args, CC1Args, TargetInclude);

    llvm::SmallString<128> BackwardInclude(Include);
    llvm::sys::path::append(BackwardInclude, "backward");
    if (getVFS().exists(BackwardInclude))
      addSystemInclude(Args, CC1Args, BackwardInclude);
    return;
  }

  llvm::SmallString<128> Include(getDriver().ResourceDir);
  llvm::sys::path::append(Include, "lib", "dos32", "include", "c++");
  llvm::sys::path::append(Include, "v1");
  addSystemInclude(Args, CC1Args, Include);
}

ToolChain::CXXStdlibType MSDOSToolChain::GetDefaultCXXStdlibType() const {
  if (isNativeDOS32(getTriple()))
    return ToolChain::CST_Libcxx;
  return Generic_ELF::GetDefaultCXXStdlibType();
}

std::string MSDOSToolChain::getCompilerRTPath() const {
  if (getTriple().getArch() != llvm::Triple::ia16 &&
      !isNativeDOS32(getTriple()))
    return ToolChain::getCompilerRTPath();

  llvm::SmallString<128> Path(getDriver().ResourceDir);
  llvm::sys::path::append(Path, "lib",
                          isNativeDOS32(getTriple()) ? "dos32" : "baremetal");
  return std::string(Path);
}

ToolChain::RuntimeLibType MSDOSToolChain::GetDefaultRuntimeLibType() const {
  if (getTriple().getArch() == llvm::Triple::ia16 ||
      isNativeDOS32(getTriple()))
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
  if (llvm::isDJGPP(getTriple())) {
    // DJGPP system headers come from its selected SDK. Do not add the host's
    // generic /usr/local/include and /usr/include fallback paths.
    if (!DriverArgs.hasArg(options::OPT_nostdinc,
                           options::OPT_nostdlibinc))
      CC1Args.push_back("-nostdsysteminc");
    if (!DriverArgs.hasFlag(options::OPT_fuse_cxa_atexit,
                            options::OPT_fno_use_cxa_atexit, false))
      CC1Args.push_back("-fno-use-cxa-atexit");
    return;
  }
  if (isNativeDOS32(getTriple())) {
    // The native DOS SDK supplies its include paths above. Disable cc1's
    // generic /usr/local/include and /usr/include fallbacks.
    if (!DriverArgs.hasArg(options::OPT_nostdinc, options::OPT_nostdlibinc))
      CC1Args.push_back("-nostdsysteminc");
    return;
  }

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
  if (llvm::isDJGPP(TC.getTriple()))
    return constructDJGPPLinkJob(*this, C, JA, Output, Inputs, Args);
  if (isNativeDOS32(TC.getTriple()))
    return constructNativeDOS32LinkJob(*this, C, JA, Output, Inputs, Args);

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
