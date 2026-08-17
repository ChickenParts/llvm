//===- ASTReader.cpp - scalar_storage_order PCH state wrapper -------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Decode the scalar_storage_order pragma state packed by ASTWriter.cpp into
// the high bits of the existing one-word ms_struct pragma record. Keeping the
// original record shape lets the ordinary ASTReader validation and chaining
// machinery remain unchanged.
//
//===----------------------------------------------------------------------===//

#include "clang/Basic/PragmaKinds.h"
#include "clang/Sema/Sema.h"

namespace {

static void replayScalarStorageOrderPragma(clang::Sema *S, int PackedState) {
  switch (static_cast<unsigned>(PackedState) >> 2) {
  case 0:
    return;
  case 1:
    S->ActOnPragmaScalarStorageOrder(clang::PSSO_BigEndian);
    return;
  case 2:
    S->ActOnPragmaScalarStorageOrder(clang::PSSO_LittleEndian);
    return;
  default:
    // The AST file version and repository revision are validated before this
    // state is replayed. Treat an unknown future encoding as absent rather
    // than turning a recoverable AST mismatch into undefined Sema state.
    return;
  }
}

} // namespace

// ASTReader.cpp contains one replay call. Expand it to a single comma
// expression so the existing unbraced `if` still controls both operations.
// The self-reference is intentionally not recursively macro-expanded and
// therefore remains the original Sema member call.
#define ActOnPragmaMSStruct(...)                                             \
  ActOnPragmaMSStruct(static_cast<clang::PragmaMSStructKind>(                \
      static_cast<unsigned>(PragmaMSStructState) & 0x3)),                    \
      replayScalarStorageOrderPragma(SemaObj, PragmaMSStructState)

#include "ASTReader.inc"

#undef ActOnPragmaMSStruct
