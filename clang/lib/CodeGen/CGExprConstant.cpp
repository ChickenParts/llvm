//===--- CGExprConstant.cpp - Emit LLVM Code from Constant Expressions ----===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// The preserved implementation is in CGExprConstant.inc. Include all of its
// dependencies first, then install narrowly scoped aliases for complete field
// constant conversion. The bit-field method is declared twice: the preserved
// implementation is renamed as a reference implementation, while calls are
// routed to the byte-permuting definition below.
//
//===----------------------------------------------------------------------===//

#include "ABIInfoImpl.h"
#include "CGCXXABI.h"
#include "CGObjCRuntime.h"
#include "CGRecordLayout.h"
#include "CodeGenFunction.h"
#include "CodeGenModule.h"
#include "ConstantEmitter.h"
#include "TargetInfo.h"
#include "clang/AST/APValue.h"
#include "clang/AST/ASTContext.h"
#include "clang/AST/Attr.h"
#include "clang/AST/RecordLayout.h"
#include "clang/AST/StmtVisitor.h"
#include "clang/Basic/Builtins.h"
#include "llvm/ADT/STLExtras.h"
#include "llvm/ADT/Sequence.h"
#include "llvm/Analysis/ConstantFolding.h"
#include "llvm/IR/Constants.h"
#include "llvm/IR/DataLayout.h"
#include "llvm/IR/Function.h"
#include "llvm/IR/GlobalVariable.h"
#include "llvm/Support/SipHash.h"
#include <optional>

#include "ScalarStorageOrderConstant.h"

using ::clang::CodeGen::scalar_storage_order_detail::scalarStorageOrderDynCast;

// Every getParent() occurrence in the preserved implementation denotes a
// FieldDecl named Field. rememberField returns the same parent while arming
// conversion only for non-bitfield fields of reverse-order records.
#define getParent()                                                          \
  getParent()                                                                \
      ? ::clang::CodeGen::scalar_storage_order_detail::rememberField(Field,   \
                                                                      CGM)    \
      : nullptr
#define dyn_cast scalarStorageOrderDynCast

// The preserved constant bit-field writer remaps only the starting byte of a
// field. That cannot represent fields crossing byte boundaries. During the
// class declaration, declare both the preserved and replacement methods. At
// the AppendField definition, reduce the macro to a simple legacy rename; at
// EmitDesignatedInitUpdater, restore the original spelling so subsequent calls
// bind to the replacement method. The one-shot AppendField macros count its
// declaration and definition without touching later calls.
#pragma push_macro("AppendBitField")
#undef AppendBitField
#define AppendBitField AppendBitFieldLegacy
#pragma push_macro("AppendBitField")
#undef AppendBitField
#define AppendBitField(...)                                                  \
  AppendBitFieldLegacy(__VA_ARGS__);                                         \
  bool AppendBitField(__VA_ARGS__)

#pragma push_macro("AppendField")
#undef AppendField
#define AppendField(...)                                                     \
  _Pragma("pop_macro(\"AppendBitField\")")                                \
  _Pragma("pop_macro(\"AppendField\")") AppendField(__VA_ARGS__)
#pragma push_macro("AppendField")
#undef AppendField
#define AppendField                                                          \
  _Pragma("pop_macro(\"AppendField\")") (AppendField)

#pragma push_macro("EmitDesignatedInitUpdater")
#undef EmitDesignatedInitUpdater
#define EmitDesignatedInitUpdater                                            \
  _Pragma("pop_macro(\"AppendBitField\")")                                \
  _Pragma("pop_macro(\"EmitDesignatedInitUpdater\")")                    \
      EmitDesignatedInitUpdater

#include "CGExprConstant.inc"

#undef dyn_cast
#undef getParent

#pragma push_macro("AppendBitField")
#undef AppendBitField
namespace {

bool ConstStructBuilder::AppendBitField(const FieldDecl *Field,
                                        uint64_t FieldOffset,
                                        llvm::Constant *C,
                                        bool AllowOverwrite) {
  (void)FieldOffset;

  llvm::ConstantInt *CI = llvm::dyn_cast<llvm::ConstantInt>(C);
  if (!CI) {
    // Constants for long _BitInt types can be split into individual bytes.
    // Fold those bytes back into an integer before placing the bit-field.
    llvm::Type *LoadType =
        CGM.getTypes().convertTypeForLoadStore(Field->getType(), C->getType());
    llvm::Constant *FoldedConstant = llvm::ConstantFoldLoadFromConst(
        C, LoadType, llvm::APInt::getZero(32), CGM.getDataLayout());
    CI = llvm::dyn_cast_if_present<llvm::ConstantInt>(FoldedConstant);
    if (!CI)
      return false;
  }

  const RecordDecl *RD = Field->getParent();
  const CGRecordLayout &RL = CGM.getTypes().getCGRecordLayout(RD);
  const CGBitFieldInfo &Info = RL.getBitFieldInfo(Field);
  llvm::APInt FieldValue = CI->getValue();

  if (Info.Size > FieldValue.getBitWidth())
    FieldValue = FieldValue.zext(Info.Size);
  else if (Info.Size < FieldValue.getBitWidth())
    FieldValue = FieldValue.trunc(Info.Size);

  const uint64_t StorageBase =
      CGM.getContext().toBits(StartOffset + Info.StorageOffset);
  if (!::clang::CodeGen::scalar_storage_order_detail::hasReverseOrder(CGM,
                                                                      RD))
    return Builder.addBits(FieldValue, StorageBase + Info.Offset,
                           AllowOverwrite);

  // Run-time access inserts/extracts the field at Info.Offset in a canonical
  // storage integer and byte-swaps that complete integer. A byte swap can map a
  // cross-byte field to discontiguous physical bit ranges, so write each field
  // bit at its exact post-swap location instead of pretending the result is one
  // contiguous range.
  constexpr uint64_t ByteWidth = 8;
  assert(Info.StorageSize % ByteWidth == 0 &&
         "scalar storage order requires byte-sized bit-field storage");
  const uint64_t StorageBytes = Info.StorageSize / ByteWidth;
  const bool TargetBigEndian = CGM.getDataLayout().isBigEndian();

  for (unsigned I = 0; I != Info.Size; ++I) {
    const uint64_t CanonicalBit = Info.Offset + I;
    const uint64_t CanonicalByte = CanonicalBit / ByteWidth;
    const uint64_t BitInByte = CanonicalBit % ByteWidth;
    assert(CanonicalByte < StorageBytes && "bit-field exceeds storage unit");

    // ConstantAggregateBuilder::addBits numbers bits in target memory order:
    // LSB-first within a byte on little-endian targets, MSB-first on big-endian
    // targets. Convert the post-bswap integer coordinate to that target memory
    // coordinate explicitly.
    const uint64_t PhysicalBit =
        TargetBigEndian
            ? CanonicalByte * ByteWidth + (ByteWidth - 1 - BitInByte)
            : (StorageBytes - 1 - CanonicalByte) * ByteWidth + BitInByte;
    llvm::APInt Bit(1, FieldValue[I] ? 1 : 0);
    if (!Builder.addBits(Bit, StorageBase + PhysicalBit, AllowOverwrite))
      return false;
  }

  return true;
}

} // namespace
#pragma pop_macro("AppendBitField")
