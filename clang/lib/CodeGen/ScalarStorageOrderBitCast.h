//===-- ScalarStorageOrderBitCast.h - SSO cast repair ----------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Padded floating values such as x86_fp80 must be byte-swapped through their
// fixed-width SSA representation rather than their larger AST object size.
// Partial-width _BitInt values are different: GCC reverses their complete
// scalar storage mode, including padding, so their temporary integer retains
// the AST storage width and is extended according to the signedness of the
// declared value before the byte swap.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_CLANG_LIB_CODEGEN_SCALARSTORAGEORDERBITCAST_H
#define LLVM_CLANG_LIB_CODEGEN_SCALARSTORAGEORDERBITCAST_H

#include "clang/AST/Type.h"
#include "llvm/ADT/Twine.h"
#include "llvm/IR/DerivedTypes.h"
#include "llvm/IR/Type.h"
#include "llvm/IR/Value.h"
#include "llvm/Support/Compiler.h"
#include <cstdint>
#include <utility>

namespace clang::CodeGen::scalar_storage_order_detail {

struct PendingScalarStorageOrderType {
  QualType ValueType;
};

inline PendingScalarStorageOrderType &pendingScalarStorageOrderType() {
  static LLVM_THREAD_LOCAL PendingScalarStorageOrderType State;
  return State;
}

inline QualType rememberScalarStorageOrderType(QualType Ty) {
  QualType ValueTy = Ty;
  if (const auto *AT = ValueTy->getAs<AtomicType>())
    ValueTy = AT->getValueType();

  PendingScalarStorageOrderType &State = pendingScalarStorageOrderType();
  State.ValueType = ValueTy->isBitIntType() ? ValueTy : QualType();
  return Ty;
}

inline llvm::Type *integerTypeForScalarStorageOrderValue(llvm::Value *Value,
                                                         llvm::Type *&DestTy) {
  if (!Value || !DestTy || !DestTy->isIntegerTy())
    return DestTy;

  llvm::TypeSize SourceBits = Value->getType()->getPrimitiveSizeInBits();
  llvm::TypeSize DestBits = DestTy->getPrimitiveSizeInBits();
  if (SourceBits.isScalable() || DestBits.isScalable() ||
      SourceBits == DestBits)
    return DestTy;

  const uint64_t Width = SourceBits.getFixedValue();
  if (Width == 0 || Width % 8 != 0)
    return DestTy;

  DestTy = llvm::IntegerType::get(DestTy->getContext(), Width);
  return DestTy;
}

inline llvm::Type *adjustScalarStorageOrderBitCastType(llvm::Value *Value,
                                                       llvm::Type *&DestTy) {
  if (!Value || Value->getType()->isIntegerTy())
    return DestTy;
  return integerTypeForScalarStorageOrderValue(Value, DestTy);
}

template <typename TypeT>
inline llvm::Type *adjustScalarStorageOrderBitCastType(llvm::Value *,
                                                       TypeT *DestTy) {
  return DestTy;
}

inline llvm::Type *adjustScalarStorageOrderIntCastType(
    llvm::Value *, llvm::Type *&DestTy, const llvm::Twine &) {
  // Integer scalar modes, including padded _BitInt values, deliberately retain
  // the AST object width. Only floating bitcasts use the narrower SSA width.
  return DestTy;
}

template <typename TypeT>
inline llvm::Type *adjustScalarStorageOrderIntCastType(
    llvm::Value *, TypeT *DestTy, const llvm::Twine &) {
  return DestTy;
}

inline bool adjustScalarStorageOrderIntCastSigned(
    llvm::Value *Value, llvm::Type *DestTy, bool IsSigned,
    const llvm::Twine &Name) {
  if (Name.str() != "bswap.cast")
    return IsSigned;

  // The pending QualType belongs to this one cast. Consuming it prevents a
  // future bswap cast from inheriting signedness if control flow or a new
  // overload changes the exact sequence of helper calls.
  const QualType ValueType =
      std::exchange(pendingScalarStorageOrderType().ValueType, QualType());
  if (!Value || !DestTy || ValueType.isNull())
    return IsSigned;

  llvm::TypeSize SourceBits = Value->getType()->getPrimitiveSizeInBits();
  llvm::TypeSize DestBits = DestTy->getPrimitiveSizeInBits();
  if (SourceBits.isScalable() || DestBits.isScalable() ||
      SourceBits.getFixedValue() >= DestBits.getFixedValue())
    return IsSigned;

  return ValueType->isSignedIntegerOrEnumerationType();
}

template <typename TypeT>
inline bool adjustScalarStorageOrderIntCastSigned(
    llvm::Value *, TypeT *, bool IsSigned, const llvm::Twine &) {
  return IsSigned;
}

} // namespace clang::CodeGen::scalar_storage_order_detail

#endif // LLVM_CLANG_LIB_CODEGEN_SCALARSTORAGEORDERBITCAST_H
