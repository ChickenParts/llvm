//===-- ScalarStorageOrderVarDecl.h - SSO variable merge hooks --*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_CLANG_LIB_SEMA_SCALARSTORAGEORDERVARDECL_H
#define LLVM_CLANG_LIB_SEMA_SCALARSTORAGEORDERVARDECL_H

#include "ScalarStorageOrderDecl.h"

namespace clang::scalar_storage_order_detail {

inline void mergeScalarStorageOrderVarDeclTypes(Sema &S, VarDecl *New,
                                                VarDecl *Old,
                                                bool MergeTypeWithOld) {
  if (New && Old && !S.getLangOpts().CPlusPlus &&
      haveIncompatibleScalarStorageOrderType(S.Context, New->getType(),
                                             Old->getType())) {
    S.Diag(New->getLocation(), diag::err_conflicting_types)
        << New->getDeclName();
    S.Diag(Old->getLocation(), diag::note_previous_declaration);
    New->setInvalidDecl();
    return;
  }

  S.MergeVarDeclTypes(New, Old, MergeTypeWithOld);
}

} // namespace clang::scalar_storage_order_detail

#endif // LLVM_CLANG_LIB_SEMA_SCALARSTORAGEORDERVARDECL_H
