//===- ScalarStorageOrder.h - Scalar storage order helpers -----*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_CLANG_AST_SCALARSTORAGEORDER_H
#define LLVM_CLANG_AST_SCALARSTORAGEORDER_H

#include "clang/AST/ASTContext.h"
#include "clang/AST/Attr.h"
#include "clang/AST/Decl.h"
#include "clang/AST/Type.h"
#include "clang/Basic/TargetInfo.h"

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

/// Return whether Ty is one of the scalar categories whose object bytes are
/// controlled by scalar_storage_order. Spell the categories out rather than
/// depending on Type::isArithmeticType(): that broad language predicate has
/// historically differed between C and C++ around enumerations, and it is too
/// easy for a future predicate change to pull vectors or another non-object
/// representation into this extension accidentally.
inline bool isScalarStorageOrderScalarType(QualType Ty) {
  const Type *T = Ty.getTypePtrOrNull();
  return T && (T->isIntegralOrEnumerationType() || T->isRealFloatingType() ||
               T->isFixedPointType() || T->isAnyComplexType());
}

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

  const Type *T = Ty.getTypePtrOrNull();
  if (!T || T->isPointerType() || T->isMemberPointerType() ||
      T->isVectorType() || !isScalarStorageOrderScalarType(Ty))
    return ScalarStorageOrderTypeClass::Unaffected;

  return IsArray ? ScalarStorageOrderTypeClass::ScalarArray
                 : ScalarStorageOrderTypeClass::Scalar;
}

inline bool isScalarStorageOrderAffectedType(QualType Ty) {
  return classifyScalarStorageOrderType(Ty) !=
         ScalarStorageOrderTypeClass::Unaffected;
}

/// Find the effective scalar-storage-order attribute without discarding typedef
/// sugar. The outermost attributed typedef wins, followed by any attributed
/// typedef it names, and finally by the underlying record declaration.
///
/// This ordering is what permits two typedef views of one RecordDecl to carry
/// opposite storage orders at the same time. Canonicalizing before this walk
/// would collapse those views and silently choose the record's order.
inline const ScalarStorageOrderAttr *
getScalarStorageOrderAttr(const ASTContext &Context, QualType Ty) {
  Ty = Ty.getNonReferenceType();
  while (!Ty.isNull()) {
    const Type *T = Ty.getTypePtr();

    if (const auto *TT = dyn_cast<TypedefType>(T))
      if (const auto *Attr =
              TT->getDecl()->getAttr<ScalarStorageOrderAttr>())
        return Attr;

    if (const auto *AT = dyn_cast<AtomicType>(T)) {
      Ty = AT->getValueType();
      continue;
    }

    if (const auto *AT = dyn_cast<ArrayType>(T)) {
      Ty = AT->getElementType();
      continue;
    }

    if (const auto *RT = dyn_cast<RecordType>(T)) {
      const RecordDecl *Record = RT->getDecl();
      // Types formed before completion can still name an earlier declaration.
      // The definition carries the completed record's effective attributes.
      if (const RecordDecl *Definition = Record->getDefinition())
        Record = Definition;
      return Record->getAttr<ScalarStorageOrderAttr>();
    }

    QualType Desugared = Ty.getSingleStepDesugaredType(Context);
    if (Desugared == Ty)
      break;
    Ty = Desugared;
  }

  return nullptr;
}

/// Return the record represented by a possibly sugared, atomic, or array type.
/// Typedef sugar is deliberately retained by getScalarStorageOrderAttr(), but
/// record identity itself is canonicalized by callers through the declaration.
inline const RecordDecl *getScalarStorageOrderRecord(const ASTContext &Context,
                                                      QualType Ty) {
  Ty = Ty.getNonReferenceType();
  while (!Ty.isNull()) {
    const Type *T = Ty.getTypePtr();

    if (const auto *AT = dyn_cast<AtomicType>(T)) {
      Ty = AT->getValueType();
      continue;
    }

    if (const auto *AT = dyn_cast<ArrayType>(T)) {
      Ty = AT->getElementType();
      continue;
    }

    if (const auto *RT = dyn_cast<RecordType>(T))
      return RT->getDecl();

    QualType Desugared = Ty.getSingleStepDesugaredType(Context);
    if (Desugared == Ty)
      break;
    Ty = Desugared;
  }

  return nullptr;
}

inline bool scalarStorageOrderUsesBigEndian(const ASTContext &Context,
                                            QualType Ty) {
  if (const auto *Attr = getScalarStorageOrderAttr(Context, Ty))
    return Attr->getScalarStorageOrder() == ScalarStorageOrderAttr::BigEndian;
  return Context.getTargetInfo().isBigEndian();
}

inline bool hasReverseScalarStorageOrder(const ASTContext &Context,
                                         QualType Ty) {
  return getScalarStorageOrderRecord(Context, Ty) &&
         scalarStorageOrderUsesBigEndian(Context, Ty) !=
             Context.getTargetInfo().isBigEndian();
}

/// Two typedef views of the same aggregate are assignment-incompatible when
/// their effective orders differ. Different records remain the responsibility
/// of ordinary C type compatibility diagnostics.
inline bool haveIncompatibleScalarStorageOrder(const ASTContext &Context,
                                               QualType LHS, QualType RHS) {
  const RecordDecl *LRecord = getScalarStorageOrderRecord(Context, LHS);
  const RecordDecl *RRecord = getScalarStorageOrderRecord(Context, RHS);
  if (!LRecord || !RRecord ||
      LRecord->getCanonicalDecl() != RRecord->getCanonicalDecl())
    return false;

  return scalarStorageOrderUsesBigEndian(Context, LHS) !=
         scalarStorageOrderUsesBigEndian(Context, RHS);
}

} // namespace clang

#endif // LLVM_CLANG_AST_SCALARSTORAGEORDER_H
