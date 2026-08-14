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
#include "clang/Lex/Lexer.h"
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

/// Return the field that introduced storage denoted by E. Indirect fields use
/// the final declaration in their chain, so an attribute on an anonymous
/// struct or union is handled while an attribute on its containing record does
/// not incorrectly propagate through the nested record.
inline const FieldDecl *getScalarStorageOrderField(const Expr *E) {
  E = E->IgnoreParenImpCasts();

  if (const auto *ME = dyn_cast<MemberExpr>(E)) {
    if (const auto *FD = dyn_cast<FieldDecl>(ME->getMemberDecl()))
      return FD;
    if (const auto *IFD = dyn_cast<IndirectFieldDecl>(ME->getMemberDecl()))
      return IFD->getAnonField();
    return nullptr;
  }

  if (const auto *ASE = dyn_cast<ArraySubscriptExpr>(E))
    return getScalarStorageOrderField(ASE->getBase());

  return nullptr;
}

/// Classify storage denoted by an expression reached through a field of a
/// reverse-order record. Array subscripts retain the association with the
/// originating field while their current result type identifies a subarray or
/// scalar leaf.
inline ScalarStorageOrderTypeClass
classifyAddressOperand(const ASTContext &Ctx, const Expr *E) {
  const FieldDecl *FD = getScalarStorageOrderField(E);
  if (!FD || !hasReverseOrder(Ctx, FD->getParent()))
    return ScalarStorageOrderTypeClass::Unaffected;
  return classifyScalarStorageOrderType(E->IgnoreParenImpCasts()->getType());
}

/// Array-to-pointer conversion is an implementation detail of subscripting and
/// must not produce -Wscalar-storage-order. It is an observable address request
/// everywhere else. Check both sides of the expression so this covers a[i],
/// (a)[i], i[a], and i[(a)] without depending on AST parent links that do not
/// exist yet when the conversion is formed.
inline bool isArraySubscriptOperand(const ASTContext &Ctx, const Expr *E) {
  const SourceManager &SM = Ctx.getSourceManager();
  const LangOptions &LangOpts = Ctx.getLangOpts();

  auto IsAdjacentToSquareBracket = [&](SourceLocation Begin,
                                       SourceLocation End) {
    if (Begin.isInvalid() || End.isInvalid())
      return false;

    if (std::optional<Token> Next =
            Lexer::findNextToken(End, SM, LangOpts))
      if (Next->is(tok::l_square))
        return true;

    if (std::optional<Token> Previous =
            Lexer::findPreviousToken(Begin, SM, LangOpts,
                                     /*IncludeComments=*/false))
      if (Previous->is(tok::l_square))
        return true;

    return false;
  };

  SourceRange Range = E->getSourceRange();
  if (IsAdjacentToSquareBracket(Range.getBegin(), Range.getEnd()))
    return true;

  // Raw token lookup intentionally declines locations inside macros. The
  // spelling locations still let us recognize the common case where the
  // subscript syntax itself is written in a macro body.
  if (Range.getBegin().isMacroID() || Range.getEnd().isMacroID())
    return IsAdjacentToSquareBracket(SM.getSpellingLoc(Range.getBegin()),
                                     SM.getSpellingLoc(Range.getEnd()));

  return false;
}

inline void diagnoseArrayDecay(const Expr *E) {
  if (!E || !E->getType()->isArrayType())
    return;

  const FieldDecl *FD = getScalarStorageOrderField(E);
  if (!FD)
    return;

  const ASTContext &Ctx = FD->getASTContext();
  if (classifyAddressOperand(Ctx, E) !=
          ScalarStorageOrderTypeClass::ScalarArray ||
      isArraySubscriptOperand(Ctx, E))
    return;

  Ctx.getDiagnostics()
      .Report(E->getExprLoc(),
              diag::warn_typecheck_address_of_scalar_storage_order_array)
      << E->getSourceRange();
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
