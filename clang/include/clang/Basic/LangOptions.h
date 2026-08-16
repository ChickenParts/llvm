//===- LangOptions.h - C Language Family Language Options -------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Define the GCC-compatible scalar-storage-order command-line state before the
// main language-options header expands LangOptions.def.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_CLANG_BASIC_SCALARSTORAGEORDERKIND_H
#define LLVM_CLANG_BASIC_SCALARSTORAGEORDERKIND_H

namespace clang {

enum class ScalarStorageOrderKind : unsigned {
  Native,
  BigEndian,
  LittleEndian,
};

} // namespace clang

#endif // LLVM_CLANG_BASIC_SCALARSTORAGEORDERKIND_H

#include "clang/Basic/LangOptionsBase.h"
