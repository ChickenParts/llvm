//===-- ScalarStorageOrderSema.h - scalar order Sema support -----*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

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

#pragma push_macro("starts_with")
#undef starts_with
#define starts_with(...)                                                     \
  _Pragma("pop_macro(\"starts_with\")") starts_with(__VA_ARGS__) && false
#include "ScalarStorageOrderPointerOperators.h"
