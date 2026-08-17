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
#include "clang/Sema/Lookup.h"

namespace clang::scalar_storage_order_detail {

inline QualType getScalarStorageOrderTypedefType(ASTContext &Context,
                                                 TypedefNameDecl *Decl) {
  return Context.getTypedefType(ElaboratedTypeKeyword::None,
                                /*Qualifier=*/std::nullopt, Decl,
                                Decl->getUnderlyingType());
}

inline bool diagnoseScalarStorageOrderTypedefRedeclaration(
    Sema &S, TypedefNameDecl *New, LookupResult &OldDecls) {
  if (!New || S.getLangOpts().CPlusPlus)
    return false;

  QualType NewType = getScalarStorageOrderTypedefType(S.Context, New);
  for (NamedDecl *Candidate : OldDecls) {
    auto *Old = dyn_cast<TypedefNameDecl>(Candidate);
    if (!Old || Old->isInvalidDecl())
      continue;

    QualType OldType = getScalarStorageOrderTypedefType(S.Context, Old);
    if (!haveIncompatibleScalarStorageOrderType(S.Context, NewType, OldType))
      continue;

    S.Diag(New->getLocation(),
           diag::err_scalar_storage_order_typedef_redefinition)
        << New->getDeclName();
    if (Old->getLocation().isValid())
      S.Diag(Old->getLocation(), diag::note_previous_declaration);
    New->setInvalidDecl();
    return true;
  }
  return false;
}

inline void mergeScalarStorageOrderTypedefNameDecl(
    Sema &S, Scope *Scope, TypedefNameDecl *New, LookupResult &OldDecls) {
  if (diagnoseScalarStorageOrderTypedefRedeclaration(S, New, OldDecls))
    return;
  S.MergeTypedefNameDecl(Scope, New, OldDecls);
}

} // namespace clang::scalar_storage_order_detail

#endif // LLVM_CLANG_LIB_SEMA_SCALARSTORAGEORDERTYPEDEFDECL_H
