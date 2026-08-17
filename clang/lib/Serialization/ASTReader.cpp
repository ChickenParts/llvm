//===- ASTReader.cpp - AST file reader with SSO pragma state --------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Preserve the upstream-sized implementation in ASTReader.inc. The writer
// stores scalar_storage_order pragma state in the high bits of the existing
// ms_struct pragma word. Restore both states when an imported PCH initializes
// Sema; old one-bit records naturally decode to the default scalar order.
//
//===----------------------------------------------------------------------===//

#include "clang/Basic/PragmaKinds.h"
#include "clang/Sema/Sema.h"
#include "clang/Serialization/ASTReader.h"

namespace {

static clang::PragmaMSStructKind restoreAndUnpackPragmaState(
    clang::Sema &SemaRef, unsigned Packed) {
  unsigned ScalarState = Packed >> 8;
  switch (ScalarState) {
  case 0:
    SemaRef.ScalarStorageOrderDefault.reset();
    break;
  case 1:
    SemaRef.ScalarStorageOrderDefault =
        clang::ScalarStorageOrderAttr::BigEndian;
    break;
  case 2:
    SemaRef.ScalarStorageOrderDefault =
        clang::ScalarStorageOrderAttr::LittleEndian;
    break;
  default:
    llvm_unreachable("invalid serialized scalar storage order pragma state");
  }

  return static_cast<clang::PragmaMSStructKind>(Packed & 0xffu);
}

} // namespace

// The preserved reader has exactly one PragmaMSStructKind cast: the value read
// from MSSTRUCT_PRAGMA_OPTIONS just before ActOnPragmaMSStruct. Replace that
// cast with unsigned so the packed high bits never form an out-of-range enum;
// restoreAndUnpackPragmaState converts only the validated low byte back to the
// real enum. The ActOn interposition stays a single statement under the
// preserved implementation's unbraced `if`.
#define PragmaMSStructKind unsigned
#define ActOnPragmaMSStruct(State)                                           \
  ActOnPragmaMSStruct(restoreAndUnpackPragmaState(*SemaObj, State))

#include "ASTReader.inc"

#undef ActOnPragmaMSStruct
#undef PragmaMSStructKind
