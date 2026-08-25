//===--- X86IA16Extended.h - Extended IA-16 target support -----*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// This file layers release-oriented IA-16 CPU and frontend policy over the
// shared X86 target implementation without duplicating the large X86 target
// header.  The factory selects this class for ia16 triples.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_CLANG_LIB_BASIC_TARGETS_X86IA16EXTENDED_H
#define LLVM_CLANG_LIB_BASIC_TARGETS_X86IA16EXTENDED_H

namespace clang {
namespace targets {

class LLVM_LIBRARY_VISIBILITY IA16ExtendedTargetInfo final
    : public IA16TargetInfo {
public:
  using IA16TargetInfo::IA16TargetInfo;

  bool isValidCPUName(StringRef Name) const override {
    return llvm::StringSwitch<bool>(Name)
        .Case("8086", true)
        .Case("80186", true)
        .Case("80286", true)
        .Case("v20", true)
        .Case("v30", true)
        .Case("80386", true)
        .Case("i386", true)
        .Case("80486", true)
        .Case("i486", true)
        .Case("80586", true)
        .Case("i586", true)
        .Case("pentium", true)
        .Case("pentium-mmx", true)
        .Case("pentium_mmx", true)
        .Default(false);
  }

  void fillValidCPUList(SmallVectorImpl<StringRef> &Values) const override {
    Values.append({"8086", "80186", "80286", "v20", "v30", "80386",
                   "i386", "80486", "i486", "80586", "i586", "pentium",
                   "pentium-mmx", "pentium_mmx"});
  }

  bool isValidTuneCPUName(StringRef Name) const override {
    return Name == "generic" || isValidCPUName(Name);
  }

  void fillValidTuneCPUList(SmallVectorImpl<StringRef> &Values) const override {
    Values.push_back("generic");
    fillValidCPUList(Values);
  }

  bool setCPU(const std::string &Name) override {
    if (!isValidCPUName(Name))
      return false;
    CPU = llvm::X86::parseArchX86(
        llvm::X86::canonicalizeIA16CPUName(Name));
    return CPU != llvm::X86::CK_None;
  }

  void setMaxAtomicWidth() override {
    // XCHG alone is not enough to implement the full C/C++ lock-free atomic
    // contract.  XADD and CMPXCHG first appear on the 80486, so pre-486
    // targets must not advertise even byte or word atomics as always lock-free.
    switch (CPU) {
    case llvm::X86::CK_i486:
    case llvm::X86::CK_i586:
    case llvm::X86::CK_Pentium:
    case llvm::X86::CK_PentiumMMX:
      MaxAtomicPromoteWidth = MaxAtomicInlineWidth = 16;
      break;
    default:
      MaxAtomicPromoteWidth = MaxAtomicInlineWidth = 0;
      break;
    }
  }

  bool validateOperandSize(const llvm::StringMap<bool> &FeatureMap,
                           StringRef Constraint,
                           unsigned Size) const override {
    // The base IA-16 target deliberately rejects every vector-register
    // constraint.  MMX is different from SSE: the eight 64-bit MM registers
    // are available on Pentium MMX while the integer core remains in 16-bit
    // mode.  Permit exactly the GCC-compatible `y` MMX register constraint.
    if (!Constraint.empty() && Constraint[0] == 'y')
      return FeatureMap.lookup("mmx") && Size <= 64;
    return IA16TargetInfo::validateOperandSize(FeatureMap, Constraint, Size);
  }
};

} // namespace targets
} // namespace clang

#endif // LLVM_CLANG_LIB_BASIC_TARGETS_X86IA16EXTENDED_H
