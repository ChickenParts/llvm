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

inline bool isIncompatibleScalarStorageOrderTypedef(
    Sema &S, const TypeDecl *Old, TypedefNameDecl *New) {
  if (New && !S.getLangOpts().CPlusPlus)
    if (const auto *OldTypedef = dyn_cast_or_null<TypedefNameDecl>(Old)) {
      QualType NewType = getScalarStorageOrderTypedefType(S.Context, New);
      QualType OldType =
          getScalarStorageOrderTypedefType(S.Context, OldTypedef);
      if (haveIncompatibleScalarStorageOrderType(S.Context, NewType,
                                                 OldType)) {
        S.Diag(New->getLocation(),
               diag::err_scalar_storage_order_typedef_redefinition)
            << New->getDeclName();
        if (OldTypedef->getLocation().isValid())
          S.Diag(OldTypedef->getLocation(), diag::note_previous_declaration);
        New->setInvalidDecl();
        return true;
      }
    }

  return S.isIncompatibleTypedef(Old, New);
}

} // namespace clang::scalar_storage_order_detail

#endif // LLVM_CLANG_LIB_SEMA_SCALARSTORAGEORDERTYPEDEFDECL_H
