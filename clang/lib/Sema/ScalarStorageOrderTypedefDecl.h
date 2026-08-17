//===-- ScalarStorageOrderTypedefDecl.h - SSO typedef hooks -----*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_CLANG_LIB_SEMA_SCALARSTORAGEORDERTYPEDEFDECL_H
#define LLVM_CLANG_LIB_SEMA_SCALARSTORAGEORDERTYPEDEFDECL_H

#include "ScalarStorageOrderVarDecl.h"

namespace clang::scalar_storage_order_detail {

inline QualType getScalarStorageOrderTypedefType(
    ASTContext &Context, const TypedefNameDecl *Decl) {
  return Context.getTypedefType(ElaboratedTypeKeyword::None,
                                /*Qualifier=*/std::nullopt, Decl,
                                Decl->getUnderlyingType());
}

/// Diagnose only the additional scalar-storage-order incompatibility. The
/// ordinary Sema::isIncompatibleTypedef call remains at its original call site
/// inside Sema, where private/member access and all existing language rules are
/// preserved.
inline bool diagnoseIncompatibleScalarStorageOrderTypedef(
    Sema &S, const TypeDecl *Old, TypedefNameDecl *New) {
  if (!New || S.getLangOpts().CPlusPlus)
    return false;

  const auto *OldTypedef = dyn_cast_or_null<TypedefNameDecl>(Old);
  if (!OldTypedef)
    return false;

  QualType NewType = getScalarStorageOrderTypedefType(S.Context, New);
  QualType OldType =
      getScalarStorageOrderTypedefType(S.Context, OldTypedef);
  if (!haveIncompatibleScalarStorageOrderType(S.Context, NewType, OldType))
    return false;

  S.Diag(New->getLocation(), diag::err_scalar_storage_order_typedef_redefinition)
      << New->getDeclName();
  if (OldTypedef->getLocation().isValid())
    S.Diag(OldTypedef->getLocation(), diag::note_previous_declaration);
  New->setInvalidDecl();
  return true;
}

} // namespace clang::scalar_storage_order_detail

#endif // LLVM_CLANG_LIB_SEMA_SCALARSTORAGEORDERTYPEDEFDECL_H
