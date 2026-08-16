//===--- CGExprConstant.cpp - Emit LLVM Code from Constant Expressions ----===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// The preserved implementation is in CGExprConstant.inc. Keep the large
// implementation intact while replacing its two scalar-storage-order field
// writers and scoping the immediate destination QualType around record builds.
// This preserves opposite-order typedef views without mutating their shared
// RecordDecl and avoids translation-unit-wide dyn_cast/getParent interception.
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
#include "clang/AST/MatrixUtils.h"
#include "clang/AST/NSAPI.h"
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

namespace {
class ConstantAggregateBuilder;

static bool EmitDesignatedInitUpdaterLegacy(
    clang::CodeGen::ConstantEmitter &Emitter, ConstantAggregateBuilder &Const,
    clang::CharUnits Offset, clang::QualType Type,
    const clang::InitListExpr *Updater);

static bool scalarStorageOrderDesignatedInitUpdater(
    clang::CodeGen::ConstantEmitter &Emitter, ConstantAggregateBuilder &Const,
    clang::CharUnits Offset, clang::QualType Type,
    const clang::InitListExpr *Updater);

class ScalarStorageOrderConstStructBuilderProxy {
public:
  static llvm::Constant *
  BuildStruct(clang::CodeGen::ConstantEmitter &Emitter,
              const clang::InitListExpr *ILE, clang::QualType Type);
  static llvm::Constant *BuildStruct(
      clang::CodeGen::ConstantEmitter &Emitter, const clang::APValue &Value,
      clang::QualType Type);
};
} // namespace

// The class declaration is the first occurrence and the preserved definition
// is the second. Declare a legacy and effective method, rename the preserved
// body to the legacy method, then route all later calls to the effective method
// defined below. The final pop restores any pre-existing macro definition.
#pragma push_macro("AppendField")
#undef AppendField
#define AppendField AppendFieldEffective
#pragma push_macro("AppendField")
#undef AppendField
#define AppendField _Pragma("pop_macro(\"AppendField\")") AppendFieldLegacy
#pragma push_macro("AppendField")
#undef AppendField
#define AppendField(...)                                                     \
  _Pragma("pop_macro(\"AppendField\")")                                  \
      AppendFieldLegacy(__VA_ARGS__);                                        \
  bool AppendFieldEffective(__VA_ARGS__)

#pragma push_macro("AppendBitField")
#undef AppendBitField
#define AppendBitField AppendBitFieldEffective
#pragma push_macro("AppendBitField")
#undef AppendBitField
#define AppendBitField                                                       \
  _Pragma("pop_macro(\"AppendBitField\")") AppendBitFieldLegacy
#pragma push_macro("AppendBitField")
#undef AppendBitField
#define AppendBitField(...)                                                  \
  _Pragma("pop_macro(\"AppendBitField\")")                               \
      AppendBitFieldLegacy(__VA_ARGS__);                                     \
  bool AppendBitFieldEffective(__VA_ARGS__)

// Rename the free designated-update implementation at its definition. Once the
// definition token has been consumed, recursive and later calls are routed
// through a wrapper that scopes the supplied Type before entering the legacy
// implementation.
#pragma push_macro("EmitDesignatedInitUpdater")
#undef EmitDesignatedInitUpdater
#define EmitDesignatedInitUpdater(...)                                       \
  scalarStorageOrderDesignatedInitUpdater(__VA_ARGS__)
#pragma push_macro("EmitDesignatedInitUpdater")
#undef EmitDesignatedInitUpdater
#define EmitDesignatedInitUpdater                                            \
  _Pragma("pop_macro(\"EmitDesignatedInitUpdater\")")                     \
      EmitDesignatedInitUpdaterLegacy

// The two original BuildStruct definitions precede all call sites. Activate a
// proxy at ConstExprEmitter::EmitRecordInitialization, then leave it active for
// the later APValue record path as well.
#pragma push_macro("ConstStructBuilder")
#undef ConstStructBuilder
#define ConstStructBuilder ScalarStorageOrderConstStructBuilderProxy
#pragma push_macro("ConstStructBuilder")
#undef ConstStructBuilder

#pragma push_macro("EmitRecordInitialization")
#undef EmitRecordInitialization
#define EmitRecordInitialization                                            \
  _Pragma("pop_macro(\"ConstStructBuilder\")")                            \
  _Pragma("pop_macro(\"EmitRecordInitialization\")")                     \
      EmitRecordInitialization

#include "CGExprConstant.inc"

#pragma pop_macro("ConstStructBuilder")
#pragma pop_macro("EmitDesignatedInitUpdater")
#pragma pop_macro("AppendBitField")
#pragma pop_macro("AppendField")

namespace {

llvm::Constant *ScalarStorageOrderConstStructBuilderProxy::BuildStruct(
    clang::CodeGen::ConstantEmitter &Emitter,
    const clang::InitListExpr *ILE, clang::QualType Type) {
  clang::CodeGen::scalar_storage_order_detail::ScopedConstantAggregateView View(
      Emitter.CGM, Type);
  return ConstStructBuilder::BuildStruct(Emitter, ILE, Type);
}

llvm::Constant *ScalarStorageOrderConstStructBuilderProxy::BuildStruct(
    clang::CodeGen::ConstantEmitter &Emitter, const clang::APValue &Value,
    clang::QualType Type) {
  clang::CodeGen::scalar_storage_order_detail::ScopedConstantAggregateView View(
      Emitter.CGM, Type);
  return ConstStructBuilder::BuildStruct(Emitter, Value, Type);
}

static bool scalarStorageOrderDesignatedInitUpdater(
    clang::CodeGen::ConstantEmitter &Emitter, ConstantAggregateBuilder &Const,
    clang::CharUnits Offset, clang::QualType Type,
    const clang::InitListExpr *Updater) {
  clang::CodeGen::scalar_storage_order_detail::ScopedConstantAggregateView View(
      Emitter.CGM, Type);
  return EmitDesignatedInitUpdaterLegacy(Emitter, Const, Offset, Type, Updater);
}

bool ConstStructBuilder::AppendFieldEffective(const FieldDecl *Field,
                                              uint64_t FieldOffset,
                                              llvm::Constant *InitCst,
                                              bool AllowOverwrite) {
  const ASTContext &Context = CGM.getContext();
  const RecordDecl *Record = Field->getParent();
  if (::clang::CodeGen::scalar_storage_order_detail::hasReverseOrder(CGM,
                                                                     Record))
    InitCst = ::clang::CodeGen::scalar_storage_order_detail::
        convertConstantForStorageOrder(CGM, Field->getType(), InitCst);

  CharUnits FieldOffsetInChars = Context.toCharUnitsFromBits(FieldOffset);
  return AppendBytes(FieldOffsetInChars, InitCst, AllowOverwrite);
}

bool ConstStructBuilder::AppendBitFieldEffective(const FieldDecl *Field,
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

  const RecordDecl *Record = Field->getParent();
  const CGRecordLayout &Layout =
      CGM.getTypes().getCGRecordLayout(Record);
  CGBitFieldInfo Info =
      ::clang::CodeGen::scalar_storage_order_detail::getConstantBitFieldInfo(
          CGM, Record, Layout.getBitFieldInfo(Field));
  llvm::APInt FieldValue = CI->getValue();

  if (Info.Size > FieldValue.getBitWidth())
    FieldValue = FieldValue.zext(Info.Size);
  else if (Info.Size < FieldValue.getBitWidth())
    FieldValue = FieldValue.trunc(Info.Size);

  const uint64_t StorageBase =
      CGM.getContext().toBits(StartOffset + Info.StorageOffset);
  if (!::clang::CodeGen::scalar_storage_order_detail::hasReverseOrder(CGM,
                                                                      Record))
    return Builder.addBits(FieldValue, StorageBase + Info.Offset,
                           AllowOverwrite);

  // Run-time access inserts/extracts the field at Info.Offset in a canonical
  // storage integer and byte-swaps that complete integer. A byte swap can map a
  // cross-byte field to discontiguous physical bit ranges, so write each field
  // bit at its exact post-swap location.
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
