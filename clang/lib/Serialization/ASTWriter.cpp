//===- ASTWriter.cpp - scalar_storage_order PCH state wrapper -------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Preserve the upstream-sized implementation in ASTWriter.inc.  The existing
// one-word ms_struct pragma record has spare high bits, so use them to carry
// the active scalar_storage_order default in PCH files without adding another
// AST record kind or changing the record's shape.
//
// Bits 0-1 retain PragmaMSStructKind. Bits 2-3 encode scalar storage order:
//   0: no active override, 1: big-endian, 2: little-endian.
// Modules deliberately do not export either pragma state; WriteAST already
// emits this record only for PCH/non-module AST files.
//
//===----------------------------------------------------------------------===//

#include "clang/AST/Attr.h"
#include "clang/Basic/PragmaKinds.h"
#include "clang/Sema/Sema.h"

namespace {

static constexpr unsigned ScalarStorageOrderPMSSTOn = clang::PMSST_ON;
static constexpr unsigned ScalarStorageOrderPMSSTOff = clang::PMSST_OFF;

} // namespace

// Evaluate the Sema state inside ASTWriter::WriteMSStructPragmaOptions. This
// preserves the access context of the original member function instead of
// routing private/friend-sensitive state through a free helper.
#define SCALAR_STORAGE_ORDER_PRAGMA_ENCODING                                \
  (!SemaRef.ScalarStorageOrderDefault                                        \
       ? 0u                                                                  \
       : (*SemaRef.ScalarStorageOrderDefault ==                              \
                  clang::ScalarStorageOrderAttr::BigEndian                   \
              ? 1u                                                          \
              : 2u))

// Keep the replacement macros inactive through the include block and record
// abbreviation tables. Activate them at the WriteMSStructPragmaOptions
// definition, then restore the original enum names at the following pragma
// writer definition.
#pragma push_macro("PMSST_ON")
#define PMSST_ON                                                            \
  (ScalarStorageOrderPMSSTOn |                                               \
   (SCALAR_STORAGE_ORDER_PRAGMA_ENCODING << 2))
#pragma push_macro("PMSST_ON")
#undef PMSST_ON

#pragma push_macro("PMSST_OFF")
#define PMSST_OFF                                                           \
  (ScalarStorageOrderPMSSTOff |                                              \
   (SCALAR_STORAGE_ORDER_PRAGMA_ENCODING << 2))
#pragma push_macro("PMSST_OFF")
#undef PMSST_OFF

#pragma push_macro("WriteMSStructPragmaOptions")
#undef WriteMSStructPragmaOptions
#define WriteMSStructPragmaOptions                                          \
  _Pragma("pop_macro(\"PMSST_ON\")")                                    \
  _Pragma("pop_macro(\"PMSST_OFF\")")                                   \
  _Pragma("pop_macro(\"WriteMSStructPragmaOptions\")")                  \
      WriteMSStructPragmaOptions

#pragma push_macro("WriteMSPointersToMembersPragmaOptions")
#undef WriteMSPointersToMembersPragmaOptions
#define WriteMSPointersToMembersPragmaOptions                               \
  _Pragma("pop_macro(\"PMSST_ON\")")                                    \
  _Pragma("pop_macro(\"PMSST_OFF\")")                                   \
  _Pragma("pop_macro(\"WriteMSPointersToMembersPragmaOptions\")")       \
      WriteMSPointersToMembersPragmaOptions

#include "ASTWriter.inc"

#undef SCALAR_STORAGE_ORDER_PRAGMA_ENCODING
