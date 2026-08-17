//===-- ScalarStorageOrderSema.h - scalar order Sema support -----*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_CLANG_LIB_SEMA_SCALARSTORAGEORDERSEMA_H
#define LLVM_CLANG_LIB_SEMA_SCALARSTORAGEORDERSEMA_H

#include "clang/AST/ASTContext.h"
#include "clang/Lex/Lexer.h"
#include <optional>

namespace clang::scalar_storage_order_detail {

/// The pointer-conversion compatibility layer exempts malloc-like calls for
/// assignment and initialization, but GCC still diagnoses those conversions
/// when the call is a return operand. The original helper recognized only an
/// immediately preceding `return` token, so harmless wrapping parentheses
/// accidentally enabled the malloc exemption.
inline bool isParenthesizedScalarStorageOrderReturn(
    const ASTContext &Context, SourceLocation Loc) {
  if (Loc.isInvalid())
    return false;

  const SourceManager &SM = Context.getSourceManager();
  const LangOptions &LangOpts = Context.getLangOpts();
  SourceLocation Cursor = SM.getExpansionLoc(Loc);

  // Only skip opening parentheses. Encountering any other token means the
  // expression is nested in another operation, where the direct-call malloc
  // exemption is either inapplicable or the outer conversion will diagnose.
  for (unsigned Count = 0; Count != 64 && Cursor.isValid(); ++Count) {
    std::optional<Token> Previous =
        Lexer::findPreviousToken(Cursor, SM, LangOpts,
                                 /*IncludeComments=*/false);
    if (!Previous)
      return false;
    if (Previous->is(tok::kw_return))
      return true;
    if (!Previous->is(tok::l_paren))
      return false;
    Cursor = Previous->getLocation();
  }

  return false;
}

} // namespace clang::scalar_storage_order_detail

// Augment the single return-token comparison in the preserved helper without
// changing any other token-kind use in SemaExpr. The self-reference to
// kw_return is intentionally not recursively expanded by the preprocessor.
#pragma push_macro("kw_return")
#undef kw_return
#define kw_return                                                            \
  kw_return) ||                                                              \
      ::clang::scalar_storage_order_detail::                                 \
          isParenthesizedScalarStorageOrderReturn(Ctx, Loc
// A reserved-looking user identifier is not necessarily a Clang builtin. The
// legacy token fallback in ScalarStorageOrderSema.inc and the semantic callee
// helper in SemaExpr.cpp both historically treated every __builtin_* spelling
// as exempt, unlike GCC. Disable that spelling shortcut exactly at each helper's
// first StringRef::starts_with call; both helpers still recognize real builtins
// through FunctionDecl::getBuiltinID(). The macro pops itself on expansion and
// therefore cannot affect later StringRef operations in SemaExpr.cpp.
#pragma push_macro("starts_with")
#undef starts_with
#define starts_with(...)                                                     \
  _Pragma("pop_macro(\"starts_with\")") starts_with(__VA_ARGS__) && false
#include "ScalarStorageOrderSema.inc"
#pragma pop_macro("kw_return")


#pragma push_macro("starts_with")
#undef starts_with
#define starts_with(...)                                                     \
  _Pragma("pop_macro(\"starts_with\")") starts_with(__VA_ARGS__) && false
#include "ScalarStorageOrderPointerOperators.h"

#endif // LLVM_CLANG_LIB_SEMA_SCALARSTORAGEORDERSEMA_H
