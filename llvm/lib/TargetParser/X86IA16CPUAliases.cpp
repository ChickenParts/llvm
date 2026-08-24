//===-- X86IA16CPUAliases.cpp - IA-16 numeric CPU aliases ---------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Keep the numeric 80386/80486 spellings accepted by the IA-16 frontend as
// true aliases of the canonical i386/i486 processor records. The underlying
// target-parser implementation is compiled with its exported entry points
// renamed to *Base; these wrappers normalize only the IA-16 aliases and leave
// every other CPU spelling unchanged.
//
//===----------------------------------------------------------------------===//

#include "llvm/TargetParser/X86TargetParser.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/ADT/StringRef.h"

using namespace llvm;

namespace llvm::X86 {

CPUKind parseArchX86Base(StringRef CPU, bool Only64Bit);
CPUKind parseTuneCPUBase(StringRef CPU, bool Only64Bit);
void fillValidCPUArchListBase(SmallVectorImpl<StringRef> &Values,
                              bool Only64Bit);
void fillValidTuneCPUListBase(SmallVectorImpl<StringRef> &Values,
                              bool Only64Bit);
void getFeaturesForCPUBase(StringRef CPU,
                           SmallVectorImpl<StringRef> &Features,
                           bool NeedPlus);

static StringRef canonicalizeIA16CPUName(StringRef CPU) {
  if (CPU == "80386")
    return "i386";
  if (CPU == "80486")
    return "i486";
  return CPU;
}

CPUKind parseArchX86(StringRef CPU, bool Only64Bit) {
  return parseArchX86Base(canonicalizeIA16CPUName(CPU), Only64Bit);
}

CPUKind parseTuneCPU(StringRef CPU, bool Only64Bit) {
  return parseTuneCPUBase(canonicalizeIA16CPUName(CPU), Only64Bit);
}

void fillValidCPUArchList(SmallVectorImpl<StringRef> &Values,
                          bool Only64Bit) {
  fillValidCPUArchListBase(Values, Only64Bit);
  if (!Only64Bit)
    Values.append({"80386", "80486"});
}

void fillValidTuneCPUList(SmallVectorImpl<StringRef> &Values,
                          bool Only64Bit) {
  fillValidTuneCPUListBase(Values, Only64Bit);
  if (!Only64Bit)
    Values.append({"80386", "80486"});
}

void getFeaturesForCPU(StringRef CPU, SmallVectorImpl<StringRef> &Features,
                       bool NeedPlus) {
  getFeaturesForCPUBase(canonicalizeIA16CPUName(CPU), Features, NeedPlus);
}

} // namespace llvm::X86
