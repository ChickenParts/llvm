//===-- ScalarStorageOrderBitCast.h - SSO cast repair ----------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Reverse-order scalar conversion must operate on a value's actual precision,
// not padded AST object size. This matters for x86_fp80 and for partial-width
// integers such as _BitInt(40). Adjust only the temporary conversion named
// "bswap.cast" (and invalid mismatched floating bitcasts) to the actual fixed
// SSA width. The caller's type variable is updated so the following bswap
// intrinsic uses the same corrected integer type.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_CLANG_LIB_CODEGEN_SCALARSTORAGEORDERBITCAST_H
#define LLVM_CLANG_LIB_CODEGEN_SCALARSTORAGEORDERBITCAST_H

#include "llvm/ADT/Twine.h"
#include "llvm/IR/DerivedTypes.h"
#include "llvm/IR/Type.h"
#include "llvm/IR/Value.h"
#include <cstdint>

namespace clang::CodeGen::scalar_storage_order_detail {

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
    llvm::Value *Value, llvm::Type *&DestTy, const llvm::Twine &Name) {
  if (!Value || !Value->getType()->isIntegerTy() ||
      Name.str() != "bswap.cast")
    return DestTy;
  return integerTypeForScalarStorageOrderValue(Value, DestTy);
}

template <typename TypeT>
inline llvm::Type *adjustScalarStorageOrderIntCastType(
    llvm::Value *, TypeT *DestTy, const llvm::Twine &) {
  return DestTy;
}

} // namespace clang::CodeGen::scalar_storage_order_detail

#endif // LLVM_CLANG_LIB_CODEGEN_SCALARSTORAGEORDERBITCAST_H
