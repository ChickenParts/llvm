//===-- CGObjCYolkSupport.h - Yolk target checks ---------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_CLANG_LIB_CODEGEN_CGOBJCYOLKSUPPORT_H
#define LLVM_CLANG_LIB_CODEGEN_CGOBJCYOLKSUPPORT_H

#include "llvm/ADT/StringRef.h"
#include "llvm/TargetParser/Triple.h"

namespace clang::CodeGen {

inline bool isSupportedYolkTarget(const llvm::Triple &Triple,
                                  unsigned LongWidth, unsigned PointerSize,
                                  bool IsLittleEndian, llvm::StringRef ABI) {
  const auto Arch = Triple.getArch();
  const bool SupportedArch = Arch == llvm::Triple::x86_64 ||
                             Arch == llvm::Triple::aarch64 ||
                             Arch == llvm::Triple::riscv64;
  if (!SupportedArch || !Triple.isOSBinFormatELF() || LongWidth != 64 ||
      PointerSize != 8 || !IsLittleEndian)
    return false;

  // The RISC-V runtime supports the standard hard-float lp64d ABI and the
  // soft-float lp64 ABI used by kernels without F/D register state. The
  // intermediate lp64f ABI is outside Yolk v1's supported target set.
  if (Arch == llvm::Triple::riscv64 && ABI != "lp64" && ABI != "lp64d")
    return false;

  return true;
}

} // namespace clang::CodeGen

#endif // LLVM_CLANG_LIB_CODEGEN_CGOBJCYOLKSUPPORT_H
