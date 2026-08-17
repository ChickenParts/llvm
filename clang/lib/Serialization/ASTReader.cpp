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
    clang::Sema &SemaRef, clang::PragmaMSStructKind PackedState) {
  unsigned Packed = static_cast<unsigned>(PackedState);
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

// This method has a single call site in ASTReader.cpp. Interpose there after
// Sema.h has declared it. The helper both restores the scalar-order state and
// returns the masked legacy value, keeping the expansion one statement under
// the preserved implementation's unbraced `if`.
#define ActOnPragmaMSStruct(State)                                           \
  ActOnPragmaMSStruct(restoreAndUnpackPragmaState(*SemaObj, State))

#include "ASTReader.inc"

#undef ActOnPragmaMSStruct
