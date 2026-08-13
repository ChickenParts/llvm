//===- ScalarStorageOrder.h - Scalar storage order helpers -----*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_CLANG_AST_SCALARSTORAGEORDER_H
#define LLVM_CLANG_AST_SCALARSTORAGEORDER_H

#include "clang/AST/Type.h"

namespace clang {

/// Describes whether a field type participates in scalar_storage_order.
///
/// GCC's extension applies to arithmetic scalar fields and to arrays whose
/// ultimate element type is arithmetic. It deliberately excludes pointers,
/// vectors, and nested record/union objects. Keeping this classification in a
/// shared helper prevents Sema, constant emission, and lvalue CodeGen from
/// drifting apart -- which is especially important for segmented targets where
/// byte-swapping a pointer would corrupt its representation.
enum class ScalarStorageOrderTypeClass {
  Unaffected,
  Scalar,
  ScalarArray,
};

inline ScalarStorageOrderTypeClass
classifyScalarStorageOrderType(QualType Ty) {
  bool IsArray = false;

  // Use the array-specific sugar-stripping helper so typedefs and qualified
  // array types are classified the same way as directly-spelled arrays.
  while (const auto *AT = Ty->getAsArrayTypeUnsafe()) {
    IsArray = true;
    Ty = AT->getElementType();
  }

  // Atomic arithmetic fields have the storage order of their value type. Use
  // getAs<> here as well so a typedef of _Atomic(T) is not missed.
  if (const auto *AT = Ty->getAs<AtomicType>())
    Ty = AT->getValueType();

  const Type *T = Ty.getTypePtr();
  if (!T || T->isPointerType() || T->isMemberPointerType() ||
      T->isVectorType() || !T->isArithmeticType())
    return ScalarStorageOrderTypeClass::Unaffected;

  return IsArray ? ScalarStorageOrderTypeClass::ScalarArray
                 : ScalarStorageOrderTypeClass::Scalar;
}

inline bool isScalarStorageOrderAffectedType(QualType Ty) {
  return classifyScalarStorageOrderType(Ty) !=
         ScalarStorageOrderTypeClass::Unaffected;
}

} // namespace clang

#endif // LLVM_CLANG_AST_SCALARSTORAGEORDER_H
