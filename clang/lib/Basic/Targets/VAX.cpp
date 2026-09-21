//===--- VAX.cpp - Implement VAX target feature support ---------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// This file implements VAX TargetInfo objects.
//
//===----------------------------------------------------------------------===//

#include "VAX.h"
#include "clang/Basic/MacroBuilder.h"
#include "llvm/ADT/StringSwitch.h"

using namespace clang;
using namespace clang::targets;

const char *const VAXTargetInfo::GCCRegNames[] = {
    "r0", "r1", "r2",  "r3", "r4", "r5", "r6", "r7",
    "r8", "r9", "r10", "r11", "ap", "fp", "sp", "pc",
};

ArrayRef<const char *> VAXTargetInfo::getGCCRegNames() const {
  return llvm::ArrayRef(GCCRegNames);
}

const TargetInfo::GCCRegAlias VAXTargetInfo::GCCRegAliases[] = {
    {{"ap"}, "r12"}, {{"fp"}, "r13"}, {{"sp"}, "r14"}, {{"pc"}, "r15"},
};

ArrayRef<TargetInfo::GCCRegAlias> VAXTargetInfo::getGCCRegAliases() const {
  return llvm::ArrayRef(GCCRegAliases);
}

bool VAXTargetInfo::isValidCPUName(StringRef Name) const {
  return llvm::StringSwitch<bool>(Name)
      .Cases({"generic", "vax"}, true)
      .Default(false);
}
void VAXTargetInfo::fillValidCPUList(
    SmallVectorImpl<StringRef> &Values) const {
  Values.emplace_back("generic");
}

bool VAXTargetInfo::setCPU(StringRef Name) {
  CPU = llvm::StringSwitch<CPUKind>(Name)
            .Cases({"generic", "vax"}, CK_GENERIC)
            .Default(CK_NONE);

  return CPU != CK_NONE;
}

bool VAXTargetInfo::hasFeature(StringRef Feature) const {
  return llvm::StringSwitch<bool>(Feature).Case("vax", true).Default(false);
}

bool VAXTargetInfo::validateAsmConstraint(
    const char *&Name, TargetInfo::ConstraintInfo &info) const {
  switch (*Name) {
  case 'g': // general operand (register, memory, or immediate)
    info.setAllowsRegister();
    info.setAllowsMemory();
    return true;
  default:
    return false;
  }
}

void VAXTargetInfo::getTargetDefines(const LangOptions &Opts,
                                       MacroBuilder &Builder) const {
  // Define __vax__ / __VAX__ when building for VAX (matches GCC vax-elf).
  Builder.defineMacro("__vax");
  Builder.defineMacro("__vax__");
  Builder.defineMacro("__VAX__");
  Builder.defineMacro("vax");
}
