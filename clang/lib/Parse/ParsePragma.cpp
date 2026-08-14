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
// GCC's canonical top-level spelling as well as the historical prefixed Clang
// spelling already provided by the included implementation.
//
//===----------------------------------------------------------------------===//

#include "clang/Lex/Preprocessor.h"

namespace clang::scalar_storage_order_pragma_detail {

inline bool isScalarStorageOrderHandler(StringRef Namespace,
                                        PragmaHandler *Handler) {
  return Namespace == "GCC" && Handler &&
         Handler->getName() == "scalar_storage_order";
}

inline void maybeAddCanonicalHandler(Preprocessor &, PragmaHandler *) {}

inline void maybeAddCanonicalHandler(Preprocessor &PP, StringRef Namespace,
                                     PragmaHandler *Handler) {
  if (isScalarStorageOrderHandler(Namespace, Handler))
    PP.AddPragmaHandler(Handler);
}

inline void maybeRemoveCanonicalHandler(Preprocessor &, PragmaHandler *) {}

inline void maybeRemoveCanonicalHandler(Preprocessor &PP, StringRef Namespace,
                                        PragmaHandler *Handler) {
  if (isScalarStorageOrderHandler(Namespace, Handler))
    PP.RemovePragmaHandler(Handler);
}

} // namespace clang::scalar_storage_order_pragma_detail

#define AddPragmaHandler(...)                                                  \
  AddPragmaHandler(__VA_ARGS__),                                               \
      ::clang::scalar_storage_order_pragma_detail::maybeAddCanonicalHandler(   \
          PP, __VA_ARGS__)
#define RemovePragmaHandler(...)                                               \
  RemovePragmaHandler(__VA_ARGS__),                                            \
      ::clang::scalar_storage_order_pragma_detail::maybeRemoveCanonicalHandler(\
          PP, __VA_ARGS__)

#include "ParsePragma.inc"

#undef RemovePragmaHandler
#undef AddPragmaHandler
