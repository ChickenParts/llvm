//===--- CGExpr.cpp - Emit LLVM Code from Expressions ---------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// The preserved implementation is in CGExpr.inc. Include all dependencies
// before narrowly interposing on the casts and lvalue construction used by
// scalar_storage_order. Padded floating-point values are loaded and stored
// through their complete object representation, while padded _BitInt values
// retain and correctly extend to their complete scalar storage mode.
//
//===----------------------------------------------------------------------===//

#include "ABIInfoImpl.h"
#include "CGCUDARuntime.h"
#include "CGCXXABI.h"
#include "CGCall.h"
#include "CGCleanup.h"
#include "CGDebugInfo.h"
#include "CGHLSLRuntime.h"
#include "CGObjCRuntime.h"
#include "CGOpenMPRuntime.h"
#include "CGRecordLayout.h"
#include "CodeGenFunction.h"
#include "CodeGenModule.h"
#include "CodeGenPGO.h"
#include "ConstantEmitter.h"
#include "TargetInfo.h"
#include "clang/AST/ASTContext.h"
#include "clang/AST/ASTLambda.h"
#include "clang/AST/Attr.h"
#include "clang/AST/DeclObjC.h"
#include "clang/AST/Expr.h"
#include "clang/AST/InferAlloc.h"
#include "clang/AST/NSAPI.h"
#include "clang/AST/ParentMapContext.h"
#include "clang/AST/StmtVisitor.h"
#include "clang/Basic/Builtins.h"
#include "clang/Basic/CodeGenOptions.h"
#include "clang/Basic/Module.h"
#include "clang/Basic/SourceManager.h"
#include "llvm/ADT/STLExtras.h"
#include "llvm/ADT/ScopeExit.h"
#include "llvm/ADT/StringExtras.h"
#include "llvm/IR/Constants.h"
#include "llvm/IR/DataLayout.h"
#include "llvm/IR/Intrinsics.h"
#include "llvm/IR/LLVMContext.h"
#include "llvm/IR/MDBuilder.h"
#include "llvm/IR/MatrixBuilder.h"
#include "llvm/Support/ConvertUTF.h"
#include "llvm/Support/Endian.h"
#include "llvm/Support/MathExtras.h"
#include "llvm/Support/Path.h"
#include "llvm/Support/xxhash.h"
#include "llvm/Transforms/Utils/SanitizerStats.h"

#include <numeric>
#include <optional>
#include <string>

#include "ScalarStorageOrderAtomic.h"
#include "ScalarStorageOrderBitCast.h"
#include "ScalarStorageOrderCodeGen.h"

namespace clang::CodeGen::scalar_storage_order_detail {

static QualType getUnqualifiedScalarStorageType(QualType Ty) {
  if (const auto *Atomic = Ty->getAs<AtomicType>())
    Ty = Atomic->getValueType();
  return Ty;
}

static bool hasPaddedFloatingStorage(CodeGenFunction &CGF, QualType Ty,
                                     llvm::Type *ValueType) {
  Ty = getUnqualifiedScalarStorageType(Ty);
  if (!Ty->isRealFloatingType() || !ValueType ||
      !ValueType->isFloatingPointTy())
    return false;

  llvm::TypeSize ValueSize = ValueType->getPrimitiveSizeInBits();
  if (ValueSize.isScalable())
    return false;

  const uint64_t ValueBits = ValueSize.getFixedValue();
  const uint64_t StorageBits = CGF.getContext().getTypeSize(Ty);
  return ValueBits != 0 && ValueBits % 8 == 0 && StorageBits % 8 == 0 &&
         StorageBits > ValueBits;
}

static bool needsLogicalRangeCheck(CodeGenFunction &CGF, QualType Ty) {
  Ty = getUnqualifiedScalarStorageType(Ty);
  const bool IsBool =
      Ty->hasBooleanRepresentation() && !Ty->isVectorType();
  return (IsBool && CGF.SanOpts.has(SanitizerKind::Bool)) ||
         (Ty->isEnumeralType() && CGF.SanOpts.has(SanitizerKind::Enum));
}

static void emitLogicalRangeCheck(CodeGenFunction &CGF, llvm::Value *Raw,
                                  QualType Ty, SourceLocation Loc) {
  if (!needsLogicalRangeCheck(CGF, Ty))
    return;
  llvm::Value *Logical = CGF.emitScalarByteSwap(Raw, Ty);
  CGF.EmitScalarRangeCheck(Logical, getUnqualifiedScalarStorageType(Ty), Loc);
}

/// Load a reverse-order non-padded scalar without attaching range information
/// to its encoded memory representation. Bool/enum sanitizers are evaluated on
/// a decoded logical value; the preserved simple-lvalue wrapper performs the
/// final decode returned to the caller.
static llvm::Value *emitReverseScalarStorageOrderLoad(
    CodeGenFunction &CGF, Address Addr, bool Volatile, QualType Ty,
    SourceLocation Loc, TBAAAccessInfo TBAAInfo, bool IsNontemporal) {
  if (auto *GV = llvm::dyn_cast<llvm::GlobalValue>(Addr.getBasePointer()))
    if (GV->isThreadLocal())
      Addr = Addr.withPointer(CGF.Builder.CreateThreadLocalAddress(GV),
                              NotKnownNonNull);

  Addr = Addr.withElementType(CGF.ConvertTypeForMem(Ty));
  llvm::LoadInst *Load =
      CGF.Builder.CreateLoad(Addr, Volatile, "sso.raw.load");
  if (IsNontemporal) {
    llvm::MDNode *Node = llvm::MDNode::get(
        Load->getContext(),
        llvm::ConstantAsMetadata::get(CGF.Builder.getInt32(1)));
    Load->setMetadata(llvm::LLVMContext::MD_nontemporal, Node);
  }
  CGF.CGM.DecorateInstructionWithTBAA(Load, TBAAInfo);

  llvm::Value *Raw = CGF.EmitFromMemory(Load, Ty);
  emitLogicalRangeCheck(CGF, Raw, Ty, Loc);
  return Raw;
}

/// Load the complete reversed object representation of a padded floating type.
/// Return the still-byte-reversed SSA-width value; the preserved lvalue wrapper
/// immediately applies emitScalarByteSwap to obtain the logical value.
static llvm::Value *emitScalarStorageOrderLoad(
    CodeGenFunction &CGF, LValue LV, SourceLocation Loc, Address Addr,
    bool Volatile, QualType Ty, LValueBaseInfo BaseInfo,
    TBAAAccessInfo TBAAInfo, bool IsNontemporal) {
  llvm::Type *ValueType = CGF.ConvertType(getUnqualifiedScalarStorageType(Ty));
  if (!LV.isReverseScalarStorageOrder())
    return CGF.EmitLoadOfScalar(Addr, Volatile, Ty, Loc, BaseInfo, TBAAInfo,
                                IsNontemporal);

  if (!hasPaddedFloatingStorage(CGF, Ty, ValueType)) {
    if (Ty->isAtomicType()) {
      llvm::Value *Raw =
          CGF.EmitLoadOfScalar(Addr, Volatile, Ty, Loc, BaseInfo, TBAAInfo,
                               IsNontemporal);
      emitLogicalRangeCheck(CGF, Raw, Ty, Loc);
      return Raw;
    }
    return emitReverseScalarStorageOrderLoad(CGF, Addr, Volatile, Ty, Loc,
                                             TBAAInfo, IsNontemporal);
  }

  if (auto *GV = llvm::dyn_cast<llvm::GlobalValue>(Addr.getBasePointer()))
    if (GV->isThreadLocal())
      Addr = Addr.withPointer(CGF.Builder.CreateThreadLocalAddress(GV),
                              NotKnownNonNull);

  const uint64_t StorageBits = CGF.getContext().getTypeSize(Ty);
  const uint64_t ValueBits =
      ValueType->getPrimitiveSizeInBits().getFixedValue();
  llvm::IntegerType *StorageType =
      llvm::IntegerType::get(CGF.getLLVMContext(), StorageBits);
  llvm::IntegerType *ValueIntegerType =
      llvm::IntegerType::get(CGF.getLLVMContext(), ValueBits);

  Address StorageAddress = Addr.withElementType(StorageType);
  llvm::Value *Bits;
  if (Ty->isAtomicType()) {
    Bits = emitScalarStorageOrderAtomicLoadBits(
        CGF, StorageAddress, StorageBits, Volatile, TBAAInfo,
        IsNontemporal);
  } else {
    llvm::LoadInst *Load = CGF.Builder.CreateLoad(StorageAddress, Volatile,
                                                  "sso.padded.load");
    if (IsNontemporal) {
      llvm::MDNode *Node = llvm::MDNode::get(
          Load->getContext(),
          llvm::ConstantAsMetadata::get(CGF.Builder.getInt32(1)));
      Load->setMetadata(llvm::LLVMContext::MD_nontemporal, Node);
    }
    CGF.CGM.DecorateInstructionWithTBAA(Load, TBAAInfo);
    Bits = Load;
  }

  const uint64_t PaddingBits = StorageBits - ValueBits;
  // In a native object the x87-style value occupies the low integer bits on a
  // little-endian target and the high integer bits on a big-endian target.
  // Reversed storage exchanges those positions.
  if (CGF.CGM.getDataLayout().isLittleEndian())
    Bits = CGF.Builder.CreateLShr(Bits, PaddingBits, "sso.padded.unpad");
  Bits = CGF.Builder.CreateTrunc(Bits, ValueIntegerType,
                                 "sso.padded.value.bits");
  return CGF.Builder.CreateBitCast(Bits, ValueType,
                                   "sso.padded.value");
}

/// Store a padded floating value after the preserved wrapper has byte-swapped
/// its SSA-width representation. Expand that value into the complete reversed
/// object representation, including the ABI padding bytes.
static void emitScalarStorageOrderStore(
    CodeGenFunction &CGF, LValue LV, llvm::Value *Value, Address Addr,
    bool Volatile, QualType Ty, LValueBaseInfo BaseInfo,
    TBAAAccessInfo TBAAInfo, bool IsInit, bool IsNontemporal) {
  if (!LV.isReverseScalarStorageOrder() ||
      !hasPaddedFloatingStorage(CGF, Ty, Value->getType())) {
    CGF.EmitStoreOfScalar(Value, Addr, Volatile, Ty, BaseInfo, TBAAInfo,
                          IsInit, IsNontemporal);
    return;
  }

  if (auto *GV = llvm::dyn_cast<llvm::GlobalValue>(Addr.getBasePointer()))
    if (GV->isThreadLocal())
      Addr = Addr.withPointer(CGF.Builder.CreateThreadLocalAddress(GV),
                              NotKnownNonNull);

  const uint64_t StorageBits = CGF.getContext().getTypeSize(Ty);
  const uint64_t ValueBits =
      Value->getType()->getPrimitiveSizeInBits().getFixedValue();
  const uint64_t PaddingBits = StorageBits - ValueBits;
  llvm::IntegerType *StorageType =
      llvm::IntegerType::get(CGF.getLLVMContext(), StorageBits);
  llvm::IntegerType *ValueIntegerType =
      llvm::IntegerType::get(CGF.getLLVMContext(), ValueBits);

  llvm::Value *Bits =
      CGF.Builder.CreateBitCast(Value, ValueIntegerType,
                                "sso.padded.value.bits");
  Bits = CGF.Builder.CreateZExt(Bits, StorageType, "sso.padded.extend");
  if (CGF.CGM.getDataLayout().isLittleEndian())
    Bits = CGF.Builder.CreateShl(Bits, PaddingBits, "sso.padded.pad");

  Address StorageAddress = Addr.withElementType(StorageType);
  if (Ty->isAtomicType() && !IsInit) {
    emitScalarStorageOrderAtomicStoreBits(
        CGF, StorageAddress, Bits, StorageBits, Volatile, TBAAInfo,
        IsNontemporal);
    return;
  }

  llvm::StoreInst *Store =
      CGF.Builder.CreateStore(Bits, StorageAddress, Volatile);
  CGF.addInstToCurrentSourceAtom(Store, Bits);

  if (IsNontemporal) {
    llvm::MDNode *Node = llvm::MDNode::get(
        Store->getContext(),
        llvm::ConstantAsMetadata::get(CGF.Builder.getInt32(1)));
    Store->setMetadata(llvm::LLVMContext::MD_nontemporal, Node);
  }
  CGF.CGM.DecorateInstructionWithTBAA(Store, TBAAInfo);
}

} // namespace clang::CodeGen::scalar_storage_order_detail

// Activate the representation-aware casts only for the two
// emitScalarByteSwap overloads. Replacements begin with the original member
// name, preserving qualified Builder calls, and the macro stack brackets the
// exact source range.
#pragma push_macro("getTypeSize")
#undef getTypeSize
#define getTypeSize(Type)                                                    \
  getTypeSize(::clang::CodeGen::scalar_storage_order_detail::                \
                  rememberScalarStorageOrderType(Type))
#pragma push_macro("getTypeSize")
#undef getTypeSize

#pragma push_macro("CreateBitCast")
#undef CreateBitCast
#define CreateBitCast(Value, Type, Name)                                     \
  CreateBitCast(                                                             \
      (Value),                                                               \
      ::clang::CodeGen::scalar_storage_order_detail::                        \
          adjustScalarStorageOrderBitCastType((Value), (Type)),              \
      (Name))
#pragma push_macro("CreateBitCast")
#undef CreateBitCast

#pragma push_macro("CreateIntCast")
#undef CreateIntCast
#define CreateIntCast(Value, Type, Signed, Name)                             \
  CreateIntCast(                                                             \
      (Value),                                                               \
      ::clang::CodeGen::scalar_storage_order_detail::                        \
          adjustScalarStorageOrderIntCastType((Value), (Type), (Name)),      \
      ::clang::CodeGen::scalar_storage_order_detail::                        \
          adjustScalarStorageOrderIntCastSigned((Value), (Type), (Signed),   \
                                                (Name)),                      \
      (Name))
#pragma push_macro("CreateIntCast")
#undef CreateIntCast

#pragma push_macro("emitScalarByteSwap")
#undef emitScalarByteSwap
#define emitScalarByteSwap                                                   \
  _Pragma("pop_macro(\"getTypeSize\")")                                  \
  _Pragma("pop_macro(\"CreateBitCast\")")                               \
  _Pragma("pop_macro(\"CreateIntCast\")")                                \
  _Pragma("pop_macro(\"emitScalarByteSwap\")")                           \
      emitScalarByteSwap

// Interpose only the seven-argument address load inside the two-argument
// simple-lvalue overload. Earlier address loads keep their normal path.
#define SSO_LOAD_ADDRESS_CALL(...)                                           \
  ::clang::CodeGen::scalar_storage_order_detail::emitScalarStorageOrderLoad( \
      *this, lvalue, Loc, __VA_ARGS__)
#pragma push_macro("SSO_LOAD_ADDRESS_CALL")
#undef SSO_LOAD_ADDRESS_CALL
#define SSO_LOAD_ADDRESS_CALL(...) EmitLoadOfScalar(__VA_ARGS__)

#define SSO_LOAD_1(A) EmitLoadOfScalar(A)
#define SSO_LOAD_2(A, B)                                                     \
  _Pragma("pop_macro(\"SSO_LOAD_ADDRESS_CALL\")") EmitLoadOfScalar(A, B)
#define SSO_LOAD_3(...) EmitLoadOfScalar(__VA_ARGS__)
#define SSO_LOAD_4(...) EmitLoadOfScalar(__VA_ARGS__)
#define SSO_LOAD_5(...) EmitLoadOfScalar(__VA_ARGS__)
#define SSO_LOAD_6(...) EmitLoadOfScalar(__VA_ARGS__)
#define SSO_LOAD_7(...) SSO_LOAD_ADDRESS_CALL(__VA_ARGS__)
#define SSO_LOAD_8(...) EmitLoadOfScalar(__VA_ARGS__)
#define SSO_SELECT_LOAD(_1, _2, _3, _4, _5, _6, _7, _8, Name, ...) Name
#pragma push_macro("EmitLoadOfScalar")
#undef EmitLoadOfScalar
#define EmitLoadOfScalar(...)                                               \
  SSO_SELECT_LOAD(__VA_ARGS__, SSO_LOAD_8, SSO_LOAD_7, SSO_LOAD_6,          \
                  SSO_LOAD_5, SSO_LOAD_4, SSO_LOAD_3, SSO_LOAD_2,           \
                  SSO_LOAD_1)(__VA_ARGS__)

#pragma push_macro("getRangeForType")
#undef getRangeForType
#define getRangeForType                                                      \
  _Pragma("pop_macro(\"getTypeSize\")")                                  \
  _Pragma("pop_macro(\"CreateBitCast\")")                               \
  _Pragma("pop_macro(\"CreateIntCast\")")                                \
  _Pragma("pop_macro(\"EmitLoadOfScalar\")")                            \
  _Pragma("pop_macro(\"getRangeForType\")")                              \
      getRangeForType

// Before the simple-lvalue store overload, eight-argument calls retain the
// ordinary address-store implementation. Entering the three-argument overload
// switches the one final address-store call to the full-storage helper.
#define SSO_STORE_ADDRESS_CALL(...) EmitStoreOfScalar(__VA_ARGS__)
#pragma push_macro("SSO_STORE_ADDRESS_CALL")
#undef SSO_STORE_ADDRESS_CALL
#define SSO_STORE_ADDRESS_CALL(...)                                          \
  ::clang::CodeGen::scalar_storage_order_detail::emitScalarStorageOrderStore(\
      *this, lvalue, __VA_ARGS__)
#pragma push_macro("SSO_STORE_ADDRESS_CALL")
#undef SSO_STORE_ADDRESS_CALL
#define SSO_STORE_ADDRESS_CALL(...) EmitStoreOfScalar(__VA_ARGS__)

#define SSO_STORE_1(A) EmitStoreOfScalar(A)
#define SSO_STORE_2(...) EmitStoreOfScalar(__VA_ARGS__)
#define SSO_STORE_3(A, B, C)                                                 \
  _Pragma("pop_macro(\"SSO_STORE_ADDRESS_CALL\")")                       \
      EmitStoreOfScalar(A, B, C)
#define SSO_STORE_4(...) EmitStoreOfScalar(__VA_ARGS__)
#define SSO_STORE_5(...) EmitStoreOfScalar(__VA_ARGS__)
#define SSO_STORE_6(...) EmitStoreOfScalar(__VA_ARGS__)
#define SSO_STORE_7(...) EmitStoreOfScalar(__VA_ARGS__)
#define SSO_STORE_8(...) SSO_STORE_ADDRESS_CALL(__VA_ARGS__)
#define SSO_SELECT_STORE(_1, _2, _3, _4, _5, _6, _7, _8, Name, ...) Name
#pragma push_macro("EmitStoreOfScalar")
#undef EmitStoreOfScalar
#define EmitStoreOfScalar(...)                                              \
  SSO_SELECT_STORE(__VA_ARGS__, SSO_STORE_8, SSO_STORE_7, SSO_STORE_6,      \
                   SSO_STORE_5, SSO_STORE_4, SSO_STORE_3, SSO_STORE_2,      \
                   SSO_STORE_1)(__VA_ARGS__)

#pragma push_macro("EmitLoadOfMatrixLValue")
#undef EmitLoadOfMatrixLValue
#define EmitLoadOfMatrixLValue                                               \
  _Pragma("pop_macro(\"EmitStoreOfScalar\")")                            \
  _Pragma("pop_macro(\"EmitLoadOfMatrixLValue\")")                       \
      EmitLoadOfMatrixLValue

// EmitLValueForField's unique MakeBitfield call marks the start of the narrow
// source range that needs typedef-aware field handling. In that range route
// both MakeAddrLValue calls through a distinct helper and hide the shared
// RecordDecl attribute from the two legacy overwrite blocks.
#pragma push_macro("MakeAddrLValue")
#undef MakeAddrLValue
#define MakeAddrLValue(...)                                                  \
  ::clang::CodeGen::scalar_storage_order_detail::                            \
      makeScalarStorageOrderAddrLValue(                                      \
          *this, base.getType(), field->getType(), __VA_ARGS__)
#pragma push_macro("MakeAddrLValue")
#undef MakeAddrLValue

#pragma push_macro("ScalarStorageOrderAttr")
#undef ScalarStorageOrderAttr
#define ScalarStorageOrderAttr                                               \
  ::clang::CodeGen::scalar_storage_order_detail::                            \
      SuppressedScalarStorageOrderAttr
#pragma push_macro("ScalarStorageOrderAttr")
#undef ScalarStorageOrderAttr

#pragma push_macro("MakeBitfield")
#undef MakeBitfield
#define MakeBitfield(Addr, Info, Type, BaseInfo, TBAAInfo)                   \
  _Pragma("pop_macro(\"MakeAddrLValue\")")                                \
  _Pragma("pop_macro(\"ScalarStorageOrderAttr\")")                       \
  _Pragma("pop_macro(\"MakeBitfield\")")                                 \
      MakeBitfield(                                                          \
          Addr,                                                              \
          ::clang::CodeGen::scalar_storage_order_detail::                    \
              adjustScalarStorageOrderBitFieldInfo(*this, base.getType(),    \
                                                    Info),                    \
          Type, BaseInfo, TBAAInfo) |                                        \
      ::clang::CodeGen::scalar_storage_order_detail::                        \
          scalarStorageOrderLValueTag(*this, base.getType(), Type)

#pragma push_macro("EmitLValueForFieldInitialization")
#undef EmitLValueForFieldInitialization
#define EmitLValueForFieldInitialization                                    \
  _Pragma("pop_macro(\"MakeAddrLValue\")")                                \
  _Pragma("pop_macro(\"ScalarStorageOrderAttr\")")                       \
  _Pragma("pop_macro(\"EmitLValueForFieldInitialization\")")             \
      EmitLValueForFieldInitialization

#include "CGExpr.inc"

#undef SSO_SELECT_STORE
#undef SSO_STORE_8
#undef SSO_STORE_7
#undef SSO_STORE_6
#undef SSO_STORE_5
#undef SSO_STORE_4
#undef SSO_STORE_3
#undef SSO_STORE_2
#undef SSO_STORE_1
#undef SSO_STORE_ADDRESS_CALL
#undef SSO_SELECT_LOAD
#undef SSO_LOAD_8
#undef SSO_LOAD_7
#undef SSO_LOAD_6
#undef SSO_LOAD_5
#undef SSO_LOAD_4
#undef SSO_LOAD_3
#undef SSO_LOAD_2
#undef SSO_LOAD_1
#undef SSO_LOAD_ADDRESS_CALL
#undef EmitLValueForFieldInitialization
#undef MakeBitfield
#undef ScalarStorageOrderAttr
#undef MakeAddrLValue
