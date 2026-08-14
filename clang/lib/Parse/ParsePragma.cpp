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
// spelling. GCC does not support either pragma spelling in C++, so leave the
// handler unregistered there and let the ordinary unknown-pragma diagnostic
// fire instead of silently applying a C-only layout extension.
//
//===----------------------------------------------------------------------===//

#include "clang/Lex/Preprocessor.h"

namespace clang::scalar_storage_order_pragma_detail {

inline bool isScalarStorageOrderHandler(StringRef Namespace,
                                        PragmaHandler *Handler) {
  return Namespace == "GCC" && Handler &&
         Handler->getName() == "scalar_storage_order";
}

inline void addPragmaHandler(Preprocessor &PP, PragmaHandler *Handler) {
  PP.AddPragmaHandler(Handler);
}

inline void addPragmaHandler(Preprocessor &PP, StringRef Namespace,
                             PragmaHandler *Handler) {
  if (!isScalarStorageOrderHandler(Namespace, Handler)) {
    PP.AddPragmaHandler(Namespace, Handler);
    return;
  }

  if (PP.getLangOpts().CPlusPlus)
    return;

  PP.AddPragmaHandler(Namespace, Handler);
  PP.AddPragmaHandler(Handler);
}

inline void removePragmaHandler(Preprocessor &PP, PragmaHandler *Handler) {
  PP.RemovePragmaHandler(Handler);
}

inline void removePragmaHandler(Preprocessor &PP, StringRef Namespace,
                                PragmaHandler *Handler) {
  if (!isScalarStorageOrderHandler(Namespace, Handler)) {
    PP.RemovePragmaHandler(Namespace, Handler);
    return;
  }

  if (PP.getLangOpts().CPlusPlus)
    return;

  PP.RemovePragmaHandler(Handler);
  PP.RemovePragmaHandler(Namespace, Handler);
}

} // namespace clang::scalar_storage_order_pragma_detail

#define AddPragmaHandler(...)                                                \
  ::clang::scalar_storage_order_pragma_detail::addPragmaHandler(PP,          \
                                                                  __VA_ARGS__)
#define RemovePragmaHandler(...)                                             \
  ::clang::scalar_storage_order_pragma_detail::removePragmaHandler(          \
      PP, __VA_ARGS__)

#include "ParsePragma.inc"

#undef RemovePragmaHandler
#undef AddPragmaHandler
