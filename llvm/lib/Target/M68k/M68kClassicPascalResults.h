//===-- M68kClassicPascalResults.h - Classic Pascal ABI helpers -*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
///
/// \file
/// Shared classification and validation for native classic Macintosh Pascal
/// caller-owned result items and custom legalized parameter forms.
///
//===----------------------------------------------------------------------===//

#ifndef LLVM_LIB_TARGET_M68K_M68KCLASSICPASCALRESULTS_H
#define LLVM_LIB_TARGET_M68K_M68KCLASSICPASCALRESULTS_H

#include "M68kCallingConv.h"
#include "M68kISelLowering.h"
#include "M68kSelectionDAGInfo.h"
#include "M68kSubtarget.h"

#include "llvm/ADT/ArrayRef.h"
#include "llvm/IR/DataLayout.h"
#include "llvm/IR/DerivedTypes.h"
#include "llvm/Support/ErrorHandling.h"

#include <cstdint>

namespace llvm::M68kClassicPascal {

inline bool isClassicPascalCC(CallingConv::ID CC, const M68kSubtarget &Subtarget) {
  return CC == CallingConv::M68k_RTD && Subtarget.isClassicMacOS();
}

struct ClassicPascalDirectResult {
  unsigned SlotBytes = 0;
  unsigned ValueBytes = 0;
  unsigned NumParts = 0;
  MVT PartVT = MVT::Other;
  bool Indirect = false;

  bool isUnsupported() const { return SlotBytes == ~0U; }
  bool hasValue() const { return NumParts != 0; }
};

/// Classify a direct source result and its caller-owned Pascal result item.
/// Real is returned inline as four bytes. Values wider than four bytes,
/// including 64-bit integers and Double, use a four-byte item containing a
/// pointer to caller-owned temporary storage.
inline ClassicPascalDirectResult
getClassicPascalDirectResult(const Type *RetTy) {
  if (!RetTy || RetTy->isVoidTy())
    return {};
  if (RetTy->isPointerTy() || RetTy->isIntegerTy(32))
    return {4, 4, 1, MVT::i32, false};
  if (RetTy->isIntegerTy(8))
    return {2, 1, 1, MVT::i8, false};
  if (RetTy->isIntegerTy(16))
    return {2, 2, 1, MVT::i16, false};
  if (RetTy->isIntegerTy(64))
    return {4, 8, 2, MVT::i32, true};
  if (RetTy->isFloatTy())
    return {4, 4, 1, MVT::i32, false};
  if (RetTy->isDoubleTy())
    return {4, 8, 2, MVT::i32, true};
  return {~0U, 0, 0, MVT::Other, false};
}

[[noreturn]] inline void diagnoseUnsupportedClassicPascalDirectResult() {
  report_fatal_error(
      "classic Macintosh Pascal direct results currently support 8-, 16-, "
      "32-, or 64-bit integers, pointers, float, and double");
}

template <typename ArgT>
bool hasExpectedDirectResultParts(
    const ClassicPascalDirectResult &Result,
    const SmallVectorImpl<ArgT> &Parts) {
  if (Parts.size() != Result.NumParts)
    return false;
  for (const ArgT &Part : Parts)
    if (Part.VT != Result.PartVT)
      return false;
  return true;
}

struct ClassicPascalFloatingParameter {
  unsigned ValueBytes = 0;
  unsigned NumParts = 0;
  const char *WideningHelper = nullptr;
  const char *NarrowingHelper = nullptr;

  bool isSupported() const { return NumParts != 0; }
};

/// Classic Pascal passes Real and Double as pointers to caller-owned ten-byte
/// SANE Extended values. LLVM softens the source values into one or two i32
/// parts; the custom call/formal hooks convert those parts through integer-only
/// runtime helpers and expose one native pointer argument to the CC machinery.
inline ClassicPascalFloatingParameter
getClassicPascalFloatingParameter(const Type *Ty) {
  if (Ty && Ty->isFloatTy())
    return {4, 1, "__mac68k_float_bits_to_extended",
            "__mac68k_extended_to_float_bits"};
  if (Ty && Ty->isDoubleTy())
    return {8, 2, "__mac68k_double_bits_to_extended",
            "__mac68k_extended_to_double_bits"};
  return {};
}

[[noreturn]] inline void diagnoseUnsupportedClassicPascalFloatingParameter() {
  report_fatal_error(
      "classic Macintosh Pascal floating parameters support only float and "
      "double through caller-owned Extended temporaries");
}

template <typename ArgT>
bool hasExpectedFloatingParameterParts(
    const ClassicPascalFloatingParameter &Parameter, ArrayRef<ArgT> Parts) {
  if (Parts.size() != Parameter.NumParts)
    return false;
  for (unsigned I = 0; I != Parts.size(); ++I)
    if (Parts[I].VT != MVT::i32 || Parts[I].PartOffset != I * 4)
      return false;
  return true;
}

struct ClassicPascalWideIntegerParameter {
  unsigned ValueBytes = 0;
  unsigned NumParts = 0;

  bool isSupported() const { return NumParts != 0; }
};

/// Classic Pascal passes a 64-bit integer directly as eight contiguous,
/// two-byte-aligned bytes. LLVM legalizes the source value into two i32 parts;
/// the custom call/formal hooks preserve their big-endian address order while
/// presenting one exact-size by-value item to the calling-convention layer.
inline ClassicPascalWideIntegerParameter
getClassicPascalWideIntegerParameter(const Type *Ty) {
  if (Ty && Ty->isIntegerTy(64))
    return {8, 2};
  return {};
}

[[noreturn]] inline void diagnoseUnsupportedClassicPascalWideIntegerParameter() {
  report_fatal_error(
      "classic Macintosh Pascal wide integer parameters require one 64-bit "
      "integer legalized into two ordered i32 parts");
}

template <typename ArgT>
bool hasExpectedWideIntegerParameterParts(
    const ClassicPascalWideIntegerParameter &Parameter, ArrayRef<ArgT> Parts) {
  if (Parts.size() != Parameter.NumParts)
    return false;
  for (unsigned I = 0; I != Parts.size(); ++I)
    if (Parts[I].VT != MVT::i32 || Parts[I].PartOffset != I * 4)
      return false;
  return true;
}

[[noreturn]] inline void diagnoseUnsupportedClassicPascalAggregateResult() {
  report_fatal_error(
      "classic Macintosh Pascal aggregate results require one fixed-size, "
      "nonempty sret value");
}

struct ClassicPascalAggregateResult {
  Type *Ty = nullptr;
  uint64_t ValueBytes = 0;
  unsigned SlotBytes = 0;

  bool isInline() const { return ValueBytes <= 4; }
};

inline ClassicPascalAggregateResult
getClassicPascalAggregateResult(Type *Ty, const DataLayout &DL) {
  if (!Ty || !Ty->isAggregateType() || !Ty->isSized())
    diagnoseUnsupportedClassicPascalAggregateResult();

  TypeSize Size = DL.getTypeAllocSize(Ty);
  if (Size.isScalable())
    diagnoseUnsupportedClassicPascalAggregateResult();

  uint64_t ValueBytes = Size.getFixedValue();
  if (ValueBytes == 0)
    diagnoseUnsupportedClassicPascalAggregateResult();

  // Inside Macintosh specifies the value itself for results of four bytes or
  // less and a pointer to caller storage for larger results. Stack items remain
  // word-aligned, so one- and three-byte inline aggregates reserve two and four
  // bytes respectively while retaining their bytes at the beginning of the
  // item.
  unsigned SlotBytes =
      ValueBytes <= 4 ? unsigned((ValueBytes + 1) & ~uint64_t(1)) : 4;
  return {Ty, ValueBytes, SlotBytes};
}

inline Type *getClassicPascalCallSRetType(
    TargetLowering::CallLoweringInfo &CLI) {
  if (CLI.Outs.empty() || !CLI.Outs.front().Flags.isSRet() ||
      CLI.getArgs().empty())
    return nullptr;

  Type *Ty = CLI.getArgs().front().IndirectType;
  if (!Ty && CLI.CB)
    Ty = CLI.CB->getParamStructRetType(0);
  return Ty;
}

inline void rejectAdditionalSRetArguments(
    const SmallVectorImpl<ISD::OutputArg> &Outs) {
  for (unsigned I = 1, E = Outs.size(); I != E; ++I)
    if (Outs[I].Flags.isSRet())
      diagnoseUnsupportedClassicPascalAggregateResult();
}

inline void rejectAdditionalSRetArguments(
    const SmallVectorImpl<ISD::InputArg> &Ins) {
  for (unsigned I = 1, E = Ins.size(); I != E; ++I)
    if (Ins[I].Flags.isSRet())
      diagnoseUnsupportedClassicPascalAggregateResult();
}

} // namespace llvm::M68kClassicPascal

#endif // LLVM_LIB_TARGET_M68K_M68KCLASSICPASCALRESULTS_H
