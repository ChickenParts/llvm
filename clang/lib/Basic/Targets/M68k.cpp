//===--- M68k.cpp - Implement M68k targets feature support-------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// This file implements M68k TargetInfo objects.
//
//===----------------------------------------------------------------------===//

#include "M68k.h"
#include "clang/Basic/Builtins.h"
#include "clang/Basic/Diagnostic.h"
#include "clang/Basic/TargetBuiltins.h"
#include "llvm/ADT/StringRef.h"
#include "llvm/ADT/StringSwitch.h"
#include "llvm/TargetParser/M68kTargetParser.h"
#include "llvm/TargetParser/TargetParser.h"

#include <cstdint>
#include <limits>
#include <optional>

namespace clang {
namespace targets {

static constexpr int NumBuiltins =
    M68k::LastTSBuiltin - Builtin::FirstTSBuiltin;

static constexpr llvm::StringTable BuiltinStrings =
    CLANG_BUILTIN_STR_TABLE_START
#define BUILTIN CLANG_BUILTIN_STR_TABLE
#include "clang/Basic/BuiltinsM68k.def"
    ;

static constexpr auto BuiltinInfos = Builtin::MakeInfos<NumBuiltins>({
#define BUILTIN CLANG_BUILTIN_ENTRY
#include "clang/Basic/BuiltinsM68k.def"
});

static bool isClassicMacTarget(const llvm::Triple &Triple) {
  // Classic Macintosh applications are serialized as CODE resources rather
  // than Mach-O. Keep ELF as the inspectable compiler/linker representation
  // and use an otherwise-unclaimed OS spelling to avoid Darwin toolchain
  // semantics: m68k-apple-classic-elf.
  return Triple.getVendor() == llvm::Triple::Apple &&
         Triple.getOS() == llvm::Triple::UnknownOS &&
         Triple.getOSName() == "classic" && Triple.isOSBinFormatELF();
}

// Linux/m68k ("old") uses the ABI from Sun Microsystems a.out
// for m68k, and uses 16-bit alignments for int/long/pointers.
//
// NetBSD/m68k uses the ABI from SVR4 for m68k,
// which uses 32-bit alignments for int/long/pointers.
//
// Ref. https://github.com/M680x0/issues/issues/13 and
// https://github.com/llvm/llvm-project/issues/199826
//
// Explicit -malign-int/-mno-align-int options override the scalar default.

M68kTargetInfo::M68kTargetInfo(const llvm::Triple &Triple,
                               const TargetOptions &Opts)
    : TargetInfo(Triple), TargetOpts(Opts) {
  SizeType = UnsignedInt;
  PtrDiffType = SignedInt;
  IntPtrType = SignedInt;

  if (Triple.isOSNextStep()) {
    // The archived NeXT compiler does not impose the declared type's
    // allocation-unit boundary on consecutive bit-fields.
    UseBitFieldTypeAlignment = false;
    // A zero-width field still imposes the historical 16-bit boundary.
    UseZeroLengthBitfieldAlignment = true;
    UseLeadingZeroLengthBitfield = false;
    ZeroLengthBitfieldBoundary = 16;
    // NeXT's shipped stddef.h defines size_t as unsigned long and ptrdiff_t
    // as long. Both types are 32 bits on M68k, but preserving their spellings
    // matters to the frontend and to source compatibility with the SDK.
    SizeType = UnsignedLong;
    PtrDiffType = SignedLong;
    IntPtrType = SignedLong;
    WCharType = UnsignedShort;
    // NeXT's gmon.ex rewrites the compiler-generated _mcount symbol to the
    // bare symbol mcount in profiled objects.
    MCountName = "\01mcount";
  }

  // Sets IntAlign/LongAlign/PointerAlign and the data layout together.  The
  // driver may still call setABI() afterwards, which re-runs this.
  ABI = (Triple.isOSNetBSD() || Triple.isOSChickenOS()) ? "align-int" : "gnu";
  setAlignmentsForABI();

  if (isClassicMacTarget(Triple)) {
    // The classic runtime has no thread-local storage, but does use the
    // historical Macintosh record-layout pragma exposed by Universal Headers.
    TLSSupported = false;
    HasAlignMac68kSupport = true;
  }
}

void M68kTargetInfo::setAlignmentsForABI() {
  // "gnu" is the historical m68k alignment: 32-bit scalars sit on 16-bit
  // boundaries, which is what the original 68000's 16-bit data bus wanted and
  // what Linux/m68k userspace is built with.  "align-int" is the System V
  // m68k supplement's natural alignment, reachable in GCC as -malign-int.
  //
  // Both halves have to move together: IntAlign/LongAlign/PointerAlign is what
  // Sema and CodeGen lay records out with, while the data layout string is what
  // the backend and every LLVM IR consumer sees.  resetDataLayout() feeds
  // getABI() straight to computeM68kDataLayout(), so they are driven from this
  // one string rather than being two constants that must be kept in sync.
  unsigned Align = ABI == "align-int" ? 32 : 16;
  IntAlign = LongAlign = LongLongAlign = Int128Align = Align;
  FloatAlign = DoubleAlign = LongDoubleAlign = Align;
  Float128Align = Ibm128Align = PointerAlign = Align;
  SuitableAlign = DefaultAlignForAttributeAligned = Align;
  resetDataLayout();
}

bool M68kTargetInfo::setABI(const std::string &Name) {
  if (Name != "gnu" && Name != "align-int")
    return false;
  ABI = Name;
  setAlignmentsForABI();
  return true;
}

bool M68kTargetInfo::setCPU(StringRef Name) {
  CPU = llvm::StringSwitch<CPUKind>(Name)
            .Case("generic", CK_68000)
            .Case("M68000", CK_68000)
            .Case("M68010", CK_68010)
            .Case("M68020", CK_68020)
            .Case("M68030", CK_68030)
            .Case("M68040", CK_68040)
            .Case("M68060", CK_68060)
            .Default(CK_Unknown);

  // The 68020 introduced CAS/CAS2, so a 4-byte atomic can be lowered inline
  // from that CPU up.  Without this the frontend keeps MaxAtomicInlineWidth at
  // 0 and warns "the access size (4 bytes) exceeds the max lock-free size
  // (0 bytes)" on every atomic -- while the backend goes on to select a native
  // cas.l anyway.  The two halves already disagreed: getTargetDefines() below
  // defines __GCC_HAVE_SYNC_COMPARE_AND_SWAP_{1,2,4} under this same CPU test.
  if (CPU >= CK_68020) {
    MaxAtomicPromoteWidth = 32;
    MaxAtomicInlineWidth = 32;
  }

  return CPU != CK_Unknown;
}

bool M68kTargetInfo::initFeatureMap(
    llvm::StringMap<bool> &Features, DiagnosticsEngine &Diags, StringRef CPU,
    const std::vector<std::string> &FeatureVec) const {
  if (!TargetInfo::initFeatureMap(Features, Diags, CPU, FeatureVec))
    return false;

  if (Features.lookup("native-fpu") && !Features.lookup("isa-68881") &&
      !Features.lookup("isa-68882")) {
    Diags.Report(diag::err_invalid_feature_combination)
        << "+native-fpu requires an 68881 or 68882 FPU";
    return false;
  }
  return true;
}

bool M68kTargetInfo::isValidGCCRegisterName(StringRef Name) const {
  StringRef RegName = Name;
  if (RegName.starts_with("%"))
    RegName = RegName.drop_front();
  if (RegName.size() == 3 && RegName.starts_with("fp") &&
      RegName[2] >= '0' && RegName[2] <= '7' &&
      !TargetOpts.FeatureMap.lookup("native-fpu"))
    return false;
  return TargetInfo::isValidGCCRegisterName(Name);
}

void M68kTargetInfo::fillValidCPUList(
    SmallVectorImpl<StringRef> &Values) const {
  Values.append(
      {"generic", "M68000", "M68010", "M68020", "M68030", "M68040", "M68060"});
}

void M68kTargetInfo::getTargetDefines(const LangOptions &Opts,
                                      MacroBuilder &Builder) const {
  Builder.defineMacro("__m68k__");

  DefineStd(Builder, "mc68000", Opts);

  if (getTriple().isOSNextStep()) {
    // The NeXT compiler's tm-next.h defines these independently of the
    // language dialect. The underscored spellings are also widely used by
    // modern NeXTSTEP sources.
    Builder.defineMacro("__ARCHITECTURE__", "\"m68k\"");
    Builder.defineMacro("m68k");
    Builder.defineMacro("__MACH__");
    Builder.defineMacro("__NeXT__");
    Builder.defineMacro("__unix__");
    Builder.defineMacro("NeXT");
    Builder.defineMacro("unix");
    if (Opts.GNUMode)
      Builder.defineMacro("_NEXT_SOURCE");
    if (!Opts.GNUMode)
      Builder.defineMacro("mc68000");
  }

  if (isClassicMacTarget(getTriple())) {
    // Do not define __MACH__: classic Mac OS applications use CODE resources,
    // not the Darwin/Mach-O ABI. These spellings cover the conventional
    // Macintosh compiler macro and an explicit, unambiguous modern spelling.
    Builder.defineMacro("__APPLE__", "1");
    Builder.defineMacro("__MACOS__", "1");
    Builder.defineMacro("__MAC_OS_CLASSIC__", "1");
    Builder.defineMacro("macintosh", "1");
    Builder.defineMacro("__macintosh", "1");
    Builder.defineMacro("__macintosh__", "1");
    Builder.defineMacro("__MC68K__", "1");
    Builder.defineMacro("__MACOS_CLASSIC__", "1");
    Builder.defineMacro("__CLASSIC_MAC_OS__", "1");
  }

  // For sub-architecture
  switch (CPU) {
  case CK_68010:
    DefineStd(Builder, "mc68010", Opts);
    break;
  case CK_68020:
    DefineStd(Builder, "mc68020", Opts);
    break;
  case CK_68030:
    DefineStd(Builder, "mc68030", Opts);
    break;
  case CK_68040:
    DefineStd(Builder, "mc68040", Opts);
    break;
  case CK_68060:
    DefineStd(Builder, "mc68060", Opts);
    break;
  default:
    break;
  }

  if (CPU >= CK_68020) {
    Builder.defineMacro("__GCC_HAVE_SYNC_COMPARE_AND_SWAP_1");
    Builder.defineMacro("__GCC_HAVE_SYNC_COMPARE_AND_SWAP_2");
    Builder.defineMacro("__GCC_HAVE_SYNC_COMPARE_AND_SWAP_4");
  }

  // Floating point
  if (TargetOpts.FeatureMap.lookup("isa-68881") ||
      TargetOpts.FeatureMap.lookup("isa-68882"))
    Builder.defineMacro("__HAVE_68881__");
}

llvm::SmallVector<Builtin::InfosShard>
M68kTargetInfo::getTargetBuiltins() const {
  return {{&BuiltinStrings, BuiltinInfos}};
}

bool M68kTargetInfo::hasFeature(StringRef Feature) const {
  // FIXME elaborate moar
  return Feature == "M68000";
}

const char *const M68kTargetInfo::GCCRegNames[] = {
    "d0", "d1", "d2", "d3", "d4", "d5", "d6", "d7",
    "a0", "a1", "a2", "a3", "a4", "a5", "a6", "sp", "pc",
    "fp0", "fp1", "fp2", "fp3", "fp4", "fp5", "fp6", "fp7"};

ArrayRef<const char *> M68kTargetInfo::getGCCRegNames() const {
  return llvm::ArrayRef(GCCRegNames);
}

const TargetInfo::GCCRegAlias M68kTargetInfo::GCCRegAliases[] = {
    {{"bp"}, "a5"},
    {{"fp"}, "a6"},
    {{"usp", "ssp", "isp", "a7"}, "sp"},
};

ArrayRef<TargetInfo::GCCRegAlias> M68kTargetInfo::getGCCRegAliases() const {
  return llvm::ArrayRef(GCCRegAliases);
}

bool M68kTargetInfo::validateAsmConstraint(
    const char *&Name, TargetInfo::ConstraintInfo &info) const {
  switch (*Name) {
  case 'f':
    if (TargetOpts.FeatureMap.lookup("native-fpu") &&
        (TargetOpts.FeatureMap.lookup("isa-68881") ||
         TargetOpts.FeatureMap.lookup("isa-68882"))) {
      info.setAllowsRegister();
      return true;
    }
    return false;
  case 'a': // address register
  case 'd': // data register
    info.setAllowsRegister();
    return true;
  case 'I': // constant integer in the range [1,8]
    info.setRequiresImmediate(1, 8);
    return true;
  case 'J': // constant signed 16-bit integer
    info.setRequiresImmediate(std::numeric_limits<int16_t>::min(),
                              std::numeric_limits<int16_t>::max());
    return true;
  case 'K': // constant that is NOT in the range of [-0x80, 0x80)
    info.setRequiresImmediate();
    return true;
  case 'L': // constant integer in the range [-8,-1]
    info.setRequiresImmediate(-8, -1);
    return true;
  case 'M': // constant that is NOT in the range of [-0x100, 0x100]
    info.setRequiresImmediate();
    return true;
  case 'N': // constant integer in the range [24,31]
    info.setRequiresImmediate(24, 31);
    return true;
  case 'O': // constant integer 16
    info.setRequiresImmediate(16);
    return true;
  case 'P': // constant integer in the range [8,15]
    info.setRequiresImmediate(8, 15);
    return true;
  case 'C':
    ++Name;
    switch (*Name) {
    case '0': // constant integer 0
      info.setRequiresImmediate(0);
      return true;
    case 'i': // integer constant
    case 'j': // integer constant that doesn't fit in 16 bits
      info.setRequiresImmediate();
      return true;
    default:
      break;
    }
    break;
  case 'Q': // address register indirect addressing
  case 'U': // address register indirect w/ constant offset addressing
    // TODO: Handle 'S' (basically 'm' when pc-rel is enforced) when
    // '-mpcrel' flag is properly handled by the driver.
    info.setAllowsMemory();
    return true;
  default:
    break;
  }
  return false;
}

std::optional<std::string>
M68kTargetInfo::handleAsmEscapedChar(char EscChar) const {
  char C;
  switch (EscChar) {
  case '.':
  case '#':
    C = EscChar;
    break;
  case '/':
    C = '%';
    break;
  case '$':
    C = 's';
    break;
  case '&':
    C = 'd';
    break;
  default:
    return std::nullopt;
  }

  return std::string(1, C);
}

std::string M68kTargetInfo::convertConstraint(const char *&Constraint) const {
  if (*Constraint == 'C')
    // Two-character constraint; add "^" hint for later parsing
    return std::string("^") + std::string(Constraint++, 2);

  return std::string(1, *Constraint);
}

std::string_view M68kTargetInfo::getClobbers() const {
  // FIXME: Is this really right?
  return "";
}

TargetInfo::BuiltinVaListKind M68kTargetInfo::getBuiltinVaListKind() const {
  return TargetInfo::VoidPtrBuiltinVaList;
}

TargetInfo::CallingConvCheckResult
M68kTargetInfo::checkCallingConvention(CallingConv CC) const {
  switch (CC) {
  case CC_C:
  case CC_M68kRTD:
    return CCCR_OK;
  default:
    return TargetInfo::checkCallingConvention(CC);
  }
}
} // namespace targets
} // namespace clang
