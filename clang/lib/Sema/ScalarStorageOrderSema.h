//===-- ScalarStorageOrderSema.h - SSO expression diagnostics ---*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_CLANG_LIB_SEMA_SCALARSTORAGEORDERSEMA_H
#define LLVM_CLANG_LIB_SEMA_SCALARSTORAGEORDERSEMA_H

#include "clang/AST/ScalarStorageOrder.h"
#include <cstddef>

namespace clang::scalar_storage_order_detail {

inline bool hasReverseOrder(const ASTContext &Ctx, const RecordDecl *RD) {
  const auto *Attr = RD ? RD->getAttr<ScalarStorageOrderAttr>() : nullptr;
  if (!Attr)
    return false;

  const bool AttrIsBigEndian =
      Attr->getScalarStorageOrder() == ScalarStorageOrderAttr::BigEndian;
  return Ctx.getTargetInfo().isBigEndian() != AttrIsBigEndian;
}

/// Classify storage denoted by an expression reached through a field of a
/// reverse-order record. For an ArraySubscriptExpr, preserve the association
/// with the original field while classifying the subarray or scalar leaf that
/// the expression now denotes.
inline ScalarStorageOrderTypeClass
classifyAddressOperand(const ASTContext &Ctx, const Expr *E) {
  E = E->IgnoreParenImpCasts();

  if (const auto *ME = dyn_cast<MemberExpr>(E)) {
    const auto *FD = dyn_cast<FieldDecl>(ME->getMemberDecl());
    if (!FD || !hasReverseOrder(Ctx, FD->getParent()))
      return ScalarStorageOrderTypeClass::Unaffected;
    return classifyScalarStorageOrderType(FD->getType());
  }

  if (const auto *ASE = dyn_cast<ArraySubscriptExpr>(E)) {
    if (classifyAddressOperand(Ctx, ASE->getBase()) ==
        ScalarStorageOrderTypeClass::Unaffected)
      return ScalarStorageOrderTypeClass::Unaffected;
    return classifyScalarStorageOrderType(E->getType());
  }

  return ScalarStorageOrderTypeClass::Unaffected;
}

/// Exact-match overload selected by expression calls from CheckAddressOfOperand.
/// The legacy helper in SemaExpr is retained under the same overload set with a
/// function-pointer marker, allowing this repair to remain narrowly scoped.
inline bool scalarStorageOrderAddressCheck(const ASTContext &Ctx, const Expr *E,
                                           std::nullptr_t) {
  return classifyAddressOperand(Ctx, E) ==
         ScalarStorageOrderTypeClass::Scalar;
}

inline void diagnoseArrayAddress(Sema &S, SourceLocation OpLoc, const Expr *E) {
  if (classifyAddressOperand(S.Context, E) !=
      ScalarStorageOrderTypeClass::ScalarArray)
    return;
  S.Diag(OpLoc,
         diag::warn_typecheck_address_of_scalar_storage_order_array)
      << E->getSourceRange();
}

} // namespace clang::scalar_storage_order_detail

#endif // LLVM_CLANG_LIB_SEMA_SCALARSTORAGEORDERSEMA_H
