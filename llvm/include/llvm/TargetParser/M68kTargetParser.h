//===-- M68kTargetParser.h - M68k target data model ------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_TARGETPARSER_M68KTARGETPARSER_H
#define LLVM_TARGETPARSER_M68KTARGETPARSER_H

#include "llvm/ADT/StringRef.h"

namespace llvm {

/// Return the canonical LLVM data layout for the M68k backend.
///
/// Classic 68K ABIs permit every multi-byte scalar at a two-byte boundary.
/// Keep 32-bit preferred alignment for long words, wide integers, and floating
/// point values so later CPUs may still place independent objects efficiently
/// without changing the ABI layout of records or stack data.
inline StringRef getM68kDataLayout() {
  return "E-m:e-p:32:16:32-i8:8:8-i16:16:16-i32:16:32-i64:16:32-"
         "i128:16:32-f32:16:32-f64:16:32-a:0:16-n8:16:32-S16";
}

} // namespace llvm

#endif // LLVM_TARGETPARSER_M68KTARGETPARSER_H
