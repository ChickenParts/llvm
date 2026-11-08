//===--- IA16Retro.h - Strengthened IA-16 frontend contracts ----*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_CLANG_LIB_BASIC_TARGETS_IA16RETRO_H
#define LLVM_CLANG_LIB_BASIC_TARGETS_IA16RETRO_H

#include "X86.h"
#include "clang/Basic/MacroBuilder.h"
#include "llvm/ADT/StringSwitch.h"
#include <optional>

namespace clang {
namespace targets {

/// Frontend adapter for the strengthened 8086-through-Pentium-MMX IA-16
/// target.  The underlying IA16TargetInfo remains shared with the X86 target
/// implementation; this adapter narrows frontend capability claims to what the
/// 16-bit backend can actually lower and exposes the complete retro CPU set.
class LLVM_LIBRARY_VISIBILITY IA16RetroTargetInfo final
    : public IA16TargetInfo {
  static StringRef normalizeCPUName(StringRef Name) {
    return llvm::X86::canonicalizeIA16CPUName(Name);
  }

  bool isPre386CPU() const {
    // CPUKind is a parser identity rather than an ordered ISA lattice. Keep the
    // architectural classification explicit so future X86 enum insertions do
    // not accidentally change IA-16 source macros or cache metadata.
    switch (CPU) {
    case llvm::X86::CK_8086:
    case llvm::X86::CK_80186:
    case llvm::X86::CK_80286:
    case llvm::X86::CK_V20:
    case llvm::X86::CK_V30:
      return true;
    default:
      return false;
    }
  }

  bool hasNativeWordAtomics() const {
    // Keep this list explicit. CPUKind is a parser identity, not an ordered ISA
    // lattice, and relying on enum ordering can silently grant IA-16 atomic
    // guarantees to a newly inserted or unrelated X86 processor kind.
    switch (CPU) {
    case llvm::X86::CK_i486:
    case llvm::X86::CK_i586:
    case llvm::X86::CK_Pentium:
    case llvm::X86::CK_PentiumMMX:
      return true;
    default:
      return false;
    }
  }

  void updateAtomicWidths() {
    // XCHG provides an atomic exchange on the earliest processors, but the C
    // lock-free contract covers the complete generic atomic operation set.
    // XADD and CMPXCHG arrive with the 486, so pre-486 targets must not claim
    // that even byte or word atomics are always lock-free.
    const unsigned Width = hasNativeWordAtomics() ? 16 : 0;
    MaxAtomicPromoteWidth = MaxAtomicInlineWidth = Width;
  }

  bool hasFarCodePointers() const {
    StringRef Model = getABI();
    return Model == "medium" || Model == "large";
  }

  void updateProgramAddressSpaceLayout() {
    std::string Layout = getDataLayoutString();
    assert(StringRef(Layout).starts_with("e-m:e") &&
           "unexpected IA-16 data-layout prefix");
    if (!StringRef(Layout).contains("-P1"))
      Layout.insert(5, "-P1");
    resetDataLayout(Layout);
  }

public:
  IA16RetroTargetInfo(const llvm::Triple &Triple, const TargetOptions &Opts)
      : IA16TargetInfo(Triple, Opts) {
    updateProgramAddressSpaceLayout();
    updateAtomicWidths();
  }

  void setMaxAtomicWidth() override { updateAtomicWidths(); }

  uint64_t getPointerWidthV(LangAS AS) const override {
    switch (getTargetAddressSpace(AS)) {
    case 1: // Program/default code address space.
      return hasFarCodePointers() ? 32 : 16;
    case 2: // Explicit near data.
    case 5: // Explicit near code.
    case 7: // CS-relative data offset, independent of the data model.
      return 16;
    case 3: // Explicit far data.
    case 4: // Huge data.
    case 6: // Explicit far code.
      return 32;
    default:
      return IA16TargetInfo::getPointerWidthV(AS);
    }
  }

  uint64_t getPointerAlignV(LangAS AS) const override {
    switch (getTargetAddressSpace(AS)) {
    case 1:
    case 2:
    case 3:
    case 4:
    case 5:
    case 6:
    case 7:
      return 16;
    default:
      return IA16TargetInfo::getPointerAlignV(AS);
    }
  }

  std::optional<LangAS>
  getFunctionTypeAddressSpace(LangAS AS) const override {
    switch (getTargetAddressSpace(AS)) {
    case 1: // Model-dependent program/default code.
    case 5: // Explicit near code.
    case 6: // Explicit far code.
      return AS;
    case 2:
      // __near is shared with near-data pointers at the source level. On a
      // function type it denotes the canonical near-code address space.
      return getLangASFromTargetAS(5);
    case 3:
      // Likewise, the historical __far spelling becomes canonical far code
      // when it qualifies a function type rather than an object type.
      return getLangASFromTargetAS(6);
    default:
      // Huge data and unrecognised target address spaces are not code
      // representations.
      return std::nullopt;
    }
  }

  bool isValidDataAddressSpace(LangAS AS) const override {
    if (!isTargetAddressSpace(AS))
      return false;

    // AS0 is the model's default data space. AS2, AS3, and AS4 are the
    // explicit near-stack, far, huge, and CS-relative data representations. Other
    // documented IA-16 spaces describe code pointers, not object data.
    switch (toTargetAddressSpace(AS)) {
    case 0:
    case 2:
    case 3:
    case 4:
    case 7:
      return true;
    default:
      return false;
    }
  }

  // The generic X86 implementation lowers these builtins through the GCC
  // runtime's __cpu_indicator_init/__cpu_model ABI.  IA-16 neither ships that
  // runtime contract nor has CPUID on most supported processors, so accepting
  // the builtins would compile cleanly and fail only at link or run time.
  bool supportsCpuSupports() const override { return false; }
  bool supportsCpuIs() const override { return false; }
  bool supportsCpuInit() const override { return false; }

  // The shared X86 cache metadata switch predates the IA-16 CPU kinds and
  // reaches llvm_unreachable for the cacheless pre-386 floors. Their optional
  // external caches had no architectural line-size contract, so report unknown
  // rather than manufacturing target metadata.
  std::optional<unsigned> getCPUCacheLineSize() const override {
    if (isPre386CPU())
      return std::nullopt;
    return X86TargetInfo::getCPUCacheLineSize();
  }

  bool isValidCPUName(StringRef Name) const override {
    return llvm::StringSwitch<bool>(normalizeCPUName(Name))
        .Cases({"8086", "80186", "80286"}, true)
        .Cases({"v20", "v30"}, true)
        .Cases({"i386", "i486", "i586"}, true)
        .Cases({"pentium", "pentium-mmx"}, true)
        .Default(false);
  }

  void fillValidCPUList(SmallVectorImpl<StringRef> &Values) const override {
    Values.append({"8086", "80186", "80286", "v20", "v30", "i386",
                   "80386", "i486", "80486", "i586", "80586",
                   "pentium", "pentium-mmx", "pentium_mmx"});
  }

  bool setCPU(StringRef Name) override {
    StringRef EffectiveCPU = normalizeCPUName(Name);
    if (!isValidCPUName(EffectiveCPU))
      return false;
    CPU = llvm::X86::parseArchX86(EffectiveCPU);
    if (CPU == llvm::X86::CK_None)
      return false;
    updateAtomicWidths();
    return true;
  }

  bool initFeatureMap(llvm::StringMap<bool> &Features, DiagnosticsEngine &Diags,
                      StringRef CPUName,
                      const std::vector<std::string> &FeaturesVec)
      const override {
    return IA16TargetInfo::initFeatureMap(
        Features, Diags, normalizeCPUName(CPUName), FeaturesVec);
  }

  bool validateOperandSize(const llvm::StringMap<bool> &FeatureMap,
                           StringRef Constraint,
                           unsigned Size) const override {
    // "y" and its "Ym" synonym select an MMX register. Consult the feature map
    // supplied for this particular function so target("mmx") works even when
    // the translation unit's default CPU is scalar Pentium.
    if (Constraint == "y" || Constraint == "Ym")
      return FeatureMap.lookup("mmx") && Size <= 64;
    return IA16TargetInfo::validateOperandSize(FeatureMap, Constraint, Size);
  }

  void getTargetDefines(const LangOptions &Opts,
                        MacroBuilder &Builder) const override {
    IA16TargetInfo::getTargetDefines(Opts, Builder);

    // IA16TargetInfo historically used __8086__ as an architecture-family
    // marker. __ia16__ and __IA16__ carry that meaning; __8086__ is a CPU claim
    // and must disappear as soon as a later processor is selected.
    if (CPU != llvm::X86::CK_8086)
      Builder.undefineMacro("__8086__");

    // The generic 32-bit X86 frontend defines i386 and FS/GS spellings for
    // every non-x86_64 target. They are false for the actual
    // 8086/186/286/V20/V30 floors and can select incompatible source code.
    if (isPre386CPU()) {
      Builder.undefineMacro("i386");
      Builder.undefineMacro("__i386");
      Builder.undefineMacro("__i386__");
      Builder.undefineMacro("__SEG_FS");
      Builder.undefineMacro("__SEG_GS");
      Builder.undefineMacro("__seg_fs");
      Builder.undefineMacro("__seg_gs");
    }

    // Generic X86 advertises 32- and 64-bit sync CAS from the architectural
    // CPU alone. IA-16 keeps ordinary i32 illegal and currently promises only
    // byte/word lock-free operations from 486 onward.
    Builder.undefineMacro("__GCC_HAVE_SYNC_COMPARE_AND_SWAP_4");
    Builder.undefineMacro("__GCC_HAVE_SYNC_COMPARE_AND_SWAP_8");
    Builder.undefineMacro("__GCC_HAVE_SYNC_COMPARE_AND_SWAP_16");
  }
};

} // namespace targets
} // namespace clang

#endif // LLVM_CLANG_LIB_BASIC_TARGETS_IA16RETRO_H
