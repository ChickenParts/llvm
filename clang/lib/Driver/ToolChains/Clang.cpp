//===-- Clang.cpp - Clang+LLVM ToolChain Implementations --------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// The preserved implementation is in Clang.inc. Include its dependencies before
// installing the narrowly scoped option-token splice below, so generated option
// declarations in headers cannot be affected.
//
//===----------------------------------------------------------------------===//

#include "Clang.h"
#include "Arch/AArch64.h"
#include "Arch/ARM.h"
#include "Arch/LoongArch.h"
#include "Arch/Mips.h"
#include "Arch/PPC.h"
#include "Arch/RISCV.h"
#include "Arch/Sparc.h"
#include "Arch/SystemZ.h"
#include "Hexagon.h"
#include "PS4CPU.h"
#include "ToolChains/Cuda.h"
#include "clang/Basic/CLWarnings.h"
#include "clang/Basic/CodeGenOptions.h"
#include "clang/Basic/HeaderInclude.h"
#include "clang/Basic/LangOptions.h"
#include "clang/Basic/MakeSupport.h"
#include "clang/Basic/ObjCRuntime.h"
#include "clang/Basic/Version.h"
#include "clang/Config/config.h"
#include "clang/Driver/Action.h"
#include "clang/Driver/CommonArgs.h"
#include "clang/Driver/Distro.h"
#include "clang/Driver/InputInfo.h"
#include "clang/Driver/SanitizerArgs.h"
#include "clang/Driver/Types.h"
#include "clang/Driver/XRayArgs.h"
#include "clang/Options/OptionUtils.h"
#include "clang/Options/Options.h"
#include "llvm/ADT/ScopeExit.h"
#include "llvm/ADT/SmallSet.h"
#include "llvm/ADT/StringExtras.h"
#include "llvm/BinaryFormat/Magic.h"
#include "llvm/Config/llvm-config.h"
#include "llvm/Frontend/Debug/Options.h"
#include "llvm/Object/ObjectFile.h"
#include "llvm/Option/ArgList.h"
#include "llvm/ProfileData/InstrProfReader.h"
#include "llvm/Support/CodeGen.h"
#include "llvm/Support/Compiler.h"
#include "llvm/Support/Compression.h"
#include "llvm/Support/Error.h"
#include "llvm/Support/FileSystem.h"
#include "llvm/Support/MathExtras.h"
#include "llvm/Support/Path.h"
#include "llvm/Support/Process.h"
#include "llvm/Support/YAMLParser.h"
#include "llvm/TargetParser/AArch64TargetParser.h"
#include "llvm/TargetParser/ARMTargetParserCommon.h"
#include "llvm/TargetParser/Host.h"
#include "llvm/TargetParser/LoongArchTargetParser.h"
#include "llvm/TargetParser/PPCTargetParser.h"
#include "llvm/TargetParser/RISCVISAInfo.h"
#include "llvm/TargetParser/RISCVTargetParser.h"
#include <cctype>

#include <iterator>

namespace {

static void addScalarStorageOrderArgs(
    const clang::driver::Driver &D, const llvm::opt::ArgList &Args,
    clang::driver::types::ID InputType, llvm::opt::ArgStringList &CmdArgs) {
  llvm::opt::Arg *A =
      Args.getLastArg(clang::driver::options::OPT_fsso_struct_EQ);
  if (!A)
    return;

  if (clang::driver::types::isCXX(InputType)) {
    D.Diag(clang::diag::warn_drv_option_valid_for_c_objc_only)
        << A->getAsString(Args);
    A->claim();
    return;
  }

  Args.AddLastArg(CmdArgs, clang::driver::options::OPT_fsso_struct_EQ);
}

} // namespace

// The preserved implementation has one direct-forwarding site for
// -fstrict-flex-arrays=. Keep that call, insert language-aware handling of
// -fsso-struct= immediately after it, then consume the original call suffix in
// a harmless sizeof expression. This avoids copying the large driver builder.
#define OPT_fstrict_flex_arrays_EQ                                           \
  OPT_fstrict_flex_arrays_EQ);                                               \
  addScalarStorageOrderArgs(D, Args, InputType, CmdArgs);                    \
  (void)sizeof(options::OPT_fstrict_flex_arrays_EQ

#include "Clang.inc"

#undef OPT_fstrict_flex_arrays_EQ
