//===--- ParsePragma.cpp - Language specific pragma parsing ---------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Keep the main implementation in ParsePragma.inc. The narrowly scoped
// registration hooks below install the scalar_storage_order handler under
// GCC's canonical top-level spelling as well as the historical prefixed
// spelling. GCC does not support either pragma spelling in C++, so both
// registrations are absent while parsing C++.
//
// The macros deliberately expand back to the original member-call identifier.
// A function-like macro is expanded even when its name follows `PP.`, so a
// replacement beginning with a qualified free function would produce invalid
// `PP.::namespace::function(...)` syntax. The comma-expression and argument
// shims below preserve the original member call and perform the extra
// registration work around it.
//
//===----------------------------------------------------------------------===//

#include "clang/AST/ASTContext.h"
#include "clang/Basic/DiagnosticParse.h"
#include "clang/Basic/PragmaKinds.h"
#include "clang/Basic/TargetInfo.h"
#include "clang/Lex/Preprocessor.h"
#include "clang/Lex/Token.h"
#include "clang/Parse/LoopHint.h"
#include "clang/Parse/Parser.h"
#include "clang/Parse/RAIIObjectsForParser.h"
#include "clang/Sema/EnterExpressionEvaluationContext.h"
#include "clang/Sema/Scope.h"
#include "clang/Sema/SemaCUDA.h"
#include "clang/Sema/SemaCodeCompletion.h"
#include "clang/Sema/SemaRISCV.h"
#include "llvm/ADT/ArrayRef.h"
#include "llvm/ADT/ScopeExit.h"
#include "llvm/ADT/StringSwitch.h"
#include <optional>
#include "clang/Parse/AttrSubMatchRulesParserStringSwitches.inc"
#include "clang/Basic/AttrSubMatchRulesList.inc"

namespace clang::scalar_storage_order_pragma_detail {

inline bool isScalarStorageOrderHandler(StringRef Namespace,
                                        PragmaHandler *Handler) {
  return Namespace == "GCC" && Handler &&
         Handler->getName() == "scalar_storage_order";
}

inline void afterAddPragmaHandler(Preprocessor &, PragmaHandler *) {}

inline void afterAddPragmaHandler(Preprocessor &PP, StringRef Namespace,
                                  PragmaHandler *Handler) {
  if (!isScalarStorageOrderHandler(Namespace, Handler))
    return;

  if (PP.getLangOpts().CPlusPlus) {
    // The preserved implementation has just installed the compatibility
    // spelling. Remove it immediately so both spellings receive Clang's normal
    // unknown-pragma diagnostic in C++.
    PP.RemovePragmaHandler(Namespace, Handler);
    return;
  }

  // In C and Objective-C, retain the existing `GCC` registration and add GCC's
  // canonical top-level spelling.
  PP.AddPragmaHandler(Handler);
}

inline PragmaHandler *prepareRemovePragmaHandler(Preprocessor &,
                                                 PragmaHandler *Handler) {
  return Handler;
}

inline StringRef prepareRemovePragmaHandler(Preprocessor &PP,
                                            StringRef Namespace,
                                            PragmaHandler *Handler) {
  if (!isScalarStorageOrderHandler(Namespace, Handler))
    return Namespace;

  if (PP.getLangOpts().CPlusPlus) {
    // initializePragmaHandlers removed this registration after installing it.
    // Reinstall it just long enough for the preserved reset path to remove it
    // normally, keeping Preprocessor's handler bookkeeping balanced.
    PP.AddPragmaHandler(Namespace, Handler);
  } else {
    // Remove the additional canonical registration before the preserved reset
    // path removes the existing compatibility registration.
    PP.RemovePragmaHandler(Handler);
  }
  return Namespace;
}

} // namespace clang::scalar_storage_order_pragma_detail

#define AddPragmaHandler(...)                                                \
  AddPragmaHandler(__VA_ARGS__),                                             \
      ::clang::scalar_storage_order_pragma_detail::afterAddPragmaHandler(    \
          PP, __VA_ARGS__)

#define SSO_REMOVE_PRAGMA_HANDLER_1(Handler)                                 \
  RemovePragmaHandler(                                                       \
      ::clang::scalar_storage_order_pragma_detail::                          \
          prepareRemovePragmaHandler(PP, Handler))
#define SSO_REMOVE_PRAGMA_HANDLER_2(Namespace, Handler)                      \
  RemovePragmaHandler(                                                       \
      ::clang::scalar_storage_order_pragma_detail::                          \
          prepareRemovePragmaHandler(PP, Namespace, Handler),                \
      Handler)
#define SSO_SELECT_REMOVE_PRAGMA_HANDLER(_1, _2, Name, ...) Name
#define RemovePragmaHandler(...)                                             \
  SSO_SELECT_REMOVE_PRAGMA_HANDLER(__VA_ARGS__,                              \
                                   SSO_REMOVE_PRAGMA_HANDLER_2,               \
                                   SSO_REMOVE_PRAGMA_HANDLER_1)(__VA_ARGS__)

#include "ParsePragma.inc"

#undef RemovePragmaHandler
#undef SSO_SELECT_REMOVE_PRAGMA_HANDLER
#undef SSO_REMOVE_PRAGMA_HANDLER_2
#undef SSO_REMOVE_PRAGMA_HANDLER_1
#undef AddPragmaHandler
