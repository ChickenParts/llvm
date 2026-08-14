//===-- ScalarStorageOrderBitCast.h - SSO bitcast repair -------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Reverse-order scalar conversion normally uses the AST storage width. Some
// floating types, notably x86_fp80, have tail padding and therefore have fewer
// SSA value bits than AST storage bits. Adjust the temporary integer type to
// the actual fixed-width SSA representation before forming a bitcast. The
// caller's type variable is updated so the following bswap intrinsic uses the
// same corrected integer type.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_CLANG_LIB_CODEGEN_SCALARSTORAGEORDERBITCAST_H
#define LLVM_CLANG_LIB_CODEGEN_SCALARSTORAGEORDERBITCAST_H

#include "llvm/IR/DerivedTypes.h"
#include "llvm/IR/Type.h"
#include "llvm/IR/Value.h"
#include <cstdint>

namespace clang::CodeGen::scalar_storage_order_detail {

inline llvm::Type *adjustScalarStorageOrderBitCastType(llvm::Value *Value,
                                                       llvm::Type *&DestTy) {
  if (!Value || !DestTy || Value->getType()->isIntegerTy() ||
      !DestTy->isIntegerTy())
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

template <typename TypeT>
inline llvm::Type *adjustScalarStorageOrderBitCastType(llvm::Value *,
                                                       TypeT *DestTy) {
  return DestTy;
}

} // namespace clang::CodeGen::scalar_storage_order_detail

#endif // LLVM_CLANG_LIB_CODEGEN_SCALARSTORAGEORDERBITCAST_H
