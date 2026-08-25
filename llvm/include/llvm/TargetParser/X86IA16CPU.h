//===- X86IA16CPU.h - IA-16 CPU spelling normalization --------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_TARGETPARSER_X86IA16CPU_H
#define LLVM_TARGETPARSER_X86IA16CPU_H

#include "llvm/ADT/StringRef.h"

namespace llvm::X86 {

/// Return the canonical X86 processor spelling for an IA-16 target.
///
/// Clang's IA-16 interface deliberately accepts the historically natural
/// numeric spellings 80386, 80486, and 80586, plus the underscore spelling
/// pentium_mmx used by some retro build systems. The shared X86 TableGen and
/// target-parser tables use i386, i486, i586, and pentium-mmx. Normalize only
/// those aliases and make an omitted or generic IA-16 CPU mean the strict 8086
/// baseline rather than generic modern X86.
inline StringRef canonicalizeIA16CPUName(StringRef CPU) {
  if (CPU.empty() || CPU == "generic")
    return "8086";
  if (CPU == "80386")
    return "i386";
  if (CPU == "80486")
    return "i486";
  if (CPU == "80586")
    return "i586";
  if (CPU == "pentium_mmx")
    return "pentium-mmx";
  return CPU;
}

/// Normalize an IA-16 tuning CPU. "generic" has no useful IA-16 scheduling
/// meaning, so tune for the selected processor instead.
inline StringRef canonicalizeIA16TuneCPUName(StringRef CPU, StringRef TuneCPU) {
  if (TuneCPU.empty() || TuneCPU == "generic")
    return canonicalizeIA16CPUName(CPU);
  return canonicalizeIA16CPUName(TuneCPU);
}

} // namespace llvm::X86

#endif // LLVM_TARGETPARSER_X86IA16CPU_H
