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

static clang::PragmaMSStructKind
unpackMSStructPragmaState(clang::PragmaMSStructKind PackedState) {
  unsigned Packed = static_cast<unsigned>(PackedState);
  return static_cast<clang::PragmaMSStructKind>(Packed & 0xffu);
}

static void restoreScalarStorageOrderPragmaState(
    clang::Sema &SemaRef, clang::PragmaMSStructKind PackedState) {
  unsigned ScalarState = static_cast<unsigned>(PackedState) >> 8;
  switch (ScalarState) {
  case 0:
    SemaRef.ScalarStorageOrderDefault.reset();
    return;
  case 1:
    SemaRef.ScalarStorageOrderDefault =
        clang::ScalarStorageOrderAttr::BigEndian;
    return;
  case 2:
    SemaRef.ScalarStorageOrderDefault =
        clang::ScalarStorageOrderAttr::LittleEndian;
    return;
  default:
    llvm_unreachable("invalid serialized scalar storage order pragma state");
  }
}

} // namespace

// This method has a single call site in ASTReader.cpp. Interpose there after
// Sema.h has declared it, mask the legacy ms_struct value, and restore the
// scalar-order state from the same serialized word.
#define ActOnPragmaMSStruct(State)                                           \
  ActOnPragmaMSStruct(unpackMSStructPragmaState(State));                     \
  restoreScalarStorageOrderPragmaState(*SemaObj, State)

#include "ASTReader.inc"

#undef ActOnPragmaMSStruct
