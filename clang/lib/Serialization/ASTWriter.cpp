//===- ASTWriter.cpp - AST file writer with SSO pragma state --------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Preserve the upstream-sized implementation in ASTWriter.inc. Extend the
// existing one-word ms_struct pragma record with scalar_storage_order state in
// otherwise-unused high bits, keeping the record shape and AST record numbers
// stable.
//
//===----------------------------------------------------------------------===//

#include "ASTWriter.h"
#include "clang/Basic/PragmaKinds.h"
#include "clang/Sema/Sema.h"
#include "clang/Serialization/ASTBitCodes.h"

namespace {

enum ScalarStorageOrderPragmaEncoding : unsigned {
  SSOPE_Default = 0,
  SSOPE_BigEndian = 1,
  SSOPE_LittleEndian = 2,
};

static unsigned packScalarStorageOrderPragmaState(
    clang::Sema &SemaRef, unsigned MSStructState) {
  unsigned ScalarState = SSOPE_Default;
  if (SemaRef.ScalarStorageOrderDefault) {
    ScalarState =
        *SemaRef.ScalarStorageOrderDefault ==
                clang::ScalarStorageOrderAttr::BigEndian
            ? SSOPE_BigEndian
            : SSOPE_LittleEndian;
  }
  return (MSStructState & 0xffu) | (ScalarState << 8);
}

} // namespace

// PMSST_ON and PMSST_OFF occur only in WriteMSStructPragmaOptions after their
// declarations have been included above. Self-reference leaves the original
// enum constant as the helper argument while replacing the emitted value.
#define PMSST_ON packScalarStorageOrderPragmaState(SemaRef, PMSST_ON)
#define PMSST_OFF packScalarStorageOrderPragmaState(SemaRef, PMSST_OFF)

#include "ASTWriter.inc"

#undef PMSST_OFF
#undef PMSST_ON
