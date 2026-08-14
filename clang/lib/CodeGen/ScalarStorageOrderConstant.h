//===-- ScalarStorageOrderConstant.h - SSO constant conversion --*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Constant initializers for reverse scalar-storage-order records must undergo
// the same representation conversion as run-time loads and stores. Arrays keep
// their element order while each affected element is converted; complex values
// keep real/imaginary order while each component is converted independently.
//
// This header also contains the narrowly scoped interception used by
// CGExprConstant.cpp while that translation unit remains split into a wrapper
// and preserved implementation file.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_CLANG_LIB_CODEGEN_SCALARSTORAGEORDERCONSTANT_H
#define LLVM_CLANG_LIB_CODEGEN_SCALARSTORAGEORDERCONSTANT_H

#include "ConstantEmitter.h"
#include "clang/AST/Attr.h"
#include "clang/AST/ScalarStorageOrder.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/Analysis/ConstantFolding.h"
#include "llvm/IR/Constants.h"
#include <cassert>
#include <cstdint>
#include <type_traits>
#include <utility>

namespace clang::CodeGen::scalar_storage_order_detail {

struct PendingConstantTransform {
  const FieldDecl *Field = nullptr;
  CodeGenModule *CGM = nullptr;
  unsigned SuppressLegacyCasts = 0;
  bool Active = false;
};

inline PendingConstantTransform &pendingConstantTransform() {
  static thread_local PendingConstantTransform State;
  return State;
}

inline void clearPendingConstantTransform() {
  pendingConstantTransform() = PendingConstantTransform();
}

inline bool hasReverseOrder(CodeGenModule &CGM, const RecordDecl *RD) {
  const auto *Attr = RD ? RD->getAttr<ScalarStorageOrderAttr>() : nullptr;
  if (!Attr)
    return false;

  const bool AttrIsBigEndian =
      Attr->getScalarStorageOrder() == ScalarStorageOrderAttr::BigEndian;
  return CGM.getContext().getTargetInfo().isBigEndian() != AttrIsBigEndian;
}

inline const RecordDecl *rememberField(const FieldDecl *Field,
                                       CodeGenModule &CGM) {
  clearPendingConstantTransform();
  const RecordDecl *Parent = Field ? Field->getParent() : nullptr;
  if (!Field || Field->isBitField() || !hasReverseOrder(CGM, Parent))
    return Parent;

  PendingConstantTransform &State = pendingConstantTransform();
  State.Field = Field;
  State.CGM = &CGM;
  State.Active = true;
  return Parent;
}

inline const RecordDecl *rememberField(const FieldDecl &Field,
                                       CodeGenModule &CGM) {
  return rememberField(&Field, CGM);
}

inline llvm::Constant *convertConstantForStorageOrder(CodeGenModule &CGM,
                                                      QualType Ty,
                                                      llvm::Constant *C);

inline llvm::Constant *getAggregateElement(llvm::Constant *C, unsigned I) {
  if (auto *CDS = llvm::dyn_cast<llvm::ConstantDataSequential>(C))
    return CDS->getElementAsConstant(I);
  return C->getAggregateElement(I);
}

inline llvm::Constant *convertArrayConstant(CodeGenModule &CGM, QualType Ty,
                                            llvm::Constant *C) {
  const auto *AT = CGM.getContext().getAsConstantArrayType(Ty);
  auto *LLArray = llvm::dyn_cast<llvm::ArrayType>(C->getType());
  if (!AT || !LLArray || C->isNullValue() ||
      llvm::isa<llvm::UndefValue>(C) || llvm::isa<llvm::PoisonValue>(C))
    return C;

  const uint64_t NumElements = AT->getZExtSize();
  if (LLArray->getNumElements() != NumElements)
    return C;

  llvm::SmallVector<llvm::Constant *, 16> Elements;
  Elements.reserve(NumElements);
  for (uint64_t I = 0; I != NumElements; ++I) {
    llvm::Constant *Element = getAggregateElement(C, I);
    if (!Element)
      return C;
    Elements.push_back(convertConstantForStorageOrder(
        CGM, AT->getElementType(), Element));
  }
  return llvm::ConstantArray::get(LLArray, Elements);
}

inline llvm::Constant *convertAtomicConstant(CodeGenModule &CGM,
                                             const AtomicType *AT,
                                             llvm::Constant *C) {
  QualType ValueTy = AT->getValueType();
  if (C->isNullValue() || llvm::isa<llvm::UndefValue>(C) ||
      llvm::isa<llvm::PoisonValue>(C))
    return C;

  // Atomics with tail padding are emitted as { value, padding }. Convert the
  // value representation and leave padding bytes in their normal state.
  if (auto *ST = llvm::dyn_cast<llvm::StructType>(C->getType())) {
    if (ST->getNumElements() == 0)
      return C;

    llvm::SmallVector<llvm::Constant *, 4> Elements;
    Elements.reserve(ST->getNumElements());
    for (unsigned I = 0; I != ST->getNumElements(); ++I) {
      llvm::Constant *Element = getAggregateElement(C, I);
      if (!Element)
        return C;
      Elements.push_back(I == 0 ? convertConstantForStorageOrder(
                                      CGM, ValueTy, Element)
                                : Element);
    }
    return llvm::ConstantStruct::get(ST, Elements);
  }

  return convertConstantForStorageOrder(CGM, ValueTy, C);
}

inline llvm::Constant *convertComplexConstant(CodeGenModule &CGM,
                                              const ComplexType *CT,
                                              llvm::Constant *C) {
  if (C->isNullValue() || llvm::isa<llvm::UndefValue>(C) ||
      llvm::isa<llvm::PoisonValue>(C))
    return C;

  auto *ST = llvm::dyn_cast<llvm::StructType>(C->getType());
  if (!ST || ST->getNumElements() != 2)
    return C;

  llvm::SmallVector<llvm::Constant *, 2> Elements;
  for (unsigned I = 0; I != 2; ++I) {
    llvm::Constant *Element = getAggregateElement(C, I);
    if (!Element)
      return C;
    Elements.push_back(convertConstantForStorageOrder(
        CGM, CT->getElementType(), Element));
  }
  return llvm::ConstantStruct::get(ST, Elements);
}

inline llvm::APInt reverseConstantBytes(llvm::APInt Value) {
  const unsigned BitWidth = Value.getBitWidth();
  assert(BitWidth % 8 == 0 && "byte reversal requires a byte-sized value");

  const unsigned ByteCount = BitWidth / 8;
  llvm::APInt Result(BitWidth, 0);
  for (unsigned SourceByte = 0; SourceByte != ByteCount; ++SourceByte) {
    llvm::APInt Byte = Value.lshr(SourceByte * 8).trunc(8).zext(BitWidth);
    Result |= Byte.shl((ByteCount - SourceByte - 1) * 8);
  }
  return Result;
}

inline llvm::Constant *convertBitIntConstant(CodeGenModule &CGM, QualType Ty,
                                             llvm::Constant *C) {
  llvm::ConstantInt *CI = llvm::dyn_cast<llvm::ConstantInt>(C);
  if (!CI) {
    llvm::Type *LoadType =
        CGM.getTypes().convertTypeForLoadStore(Ty, C->getType());
    llvm::Constant *Folded = llvm::ConstantFoldLoadFromConst(
        C, LoadType, llvm::APInt::getZero(32), CGM.getDataLayout());
    CI = llvm::dyn_cast_if_present<llvm::ConstantInt>(Folded);
  }
  if (!CI)
    return C;

  // GCC reverses the precision of a scalar mode rather than its padded object
  // size. Trim the memory representation to the declared _BitInt precision,
  // reverse those value bytes, then let normal memory emission recreate the
  // target's padding and sign/zero extension.
  const unsigned Precision = CGM.getContext().getIntWidth(Ty);
  llvm::APInt Value = CI->getValue().zextOrTrunc(Precision);
  if (Precision <= 8 || Precision % 8 != 0)
    return C;

  Value = reverseConstantBytes(Value);
  llvm::Constant *Swapped =
      llvm::ConstantInt::get(CGM.getLLVMContext(), Value);
  return ConstantEmitter::emitForMemory(CGM, Swapped, Ty);
}

inline llvm::Constant *convertScalarConstant(CodeGenModule &CGM, QualType Ty,
                                             llvm::Constant *C) {
  if (C->isNullValue() || llvm::isa<llvm::UndefValue>(C) ||
      llvm::isa<llvm::PoisonValue>(C))
    return C;

  if (const auto *AT = Ty->getAs<AtomicType>())
    return convertAtomicConstant(CGM, AT, C);
  if (const auto *CT = Ty->getAs<ComplexType>())
    return convertComplexConstant(CGM, CT, C);
  if (Ty->isBitIntType())
    return convertBitIntConstant(CGM, Ty, C);

  if (auto *CI = llvm::dyn_cast<llvm::ConstantInt>(C)) {
    llvm::APInt Value = CI->getValue();
    if (Value.getBitWidth() <= 8 || Value.getBitWidth() % 8 != 0)
      return C;
    return llvm::ConstantInt::get(CGM.getLLVMContext(),
                                  reverseConstantBytes(Value));
  }

  if (auto *CFP = llvm::dyn_cast<llvm::ConstantFP>(C)) {
    llvm::APInt Value = CFP->getValueAPF().bitcastToAPInt();
    if (Value.getBitWidth() <= 8 || Value.getBitWidth() % 8 != 0)
      return C;

    Value = reverseConstantBytes(Value);
    return llvm::ConstantFP::get(
        CGM.getLLVMContext(),
        llvm::APFloat(CFP->getValueAPF().getSemantics(), Value));
  }

  return C;
}

inline llvm::Constant *convertConstantForStorageOrder(CodeGenModule &CGM,
                                                      QualType Ty,
                                                      llvm::Constant *C) {
  if (!C)
    return C;

  switch (classifyScalarStorageOrderType(Ty)) {
  case ScalarStorageOrderTypeClass::Unaffected:
    return C;
  case ScalarStorageOrderTypeClass::ScalarArray:
    return convertArrayConstant(CGM, Ty, C);
  case ScalarStorageOrderTypeClass::Scalar:
    return convertScalarConstant(CGM, Ty, C);
  }
  llvm_unreachable("invalid scalar storage order type class");
}

// Generic forwarding replacement for dyn_cast while CGExprConstant.cpp is
// included under its narrow interception macro.
template <typename To, typename From>
inline auto scalarStorageOrderDynCast(From &&Value)
    -> decltype(llvm::dyn_cast<To>(std::forward<From>(Value))) {
  return llvm::dyn_cast<To>(std::forward<From>(Value));
}

// The first legacy scalar cast in ConstStructBuilder::AppendField is the one
// stable interception point available in the preserved implementation. Convert
// the complete field constant there, then suppress both legacy scalar-only
// branches so the transformed aggregate reaches AppendBytes unchanged.
template <typename To>
inline To *scalarStorageOrderDynCast(llvm::Constant *&C) {
  PendingConstantTransform &State = pendingConstantTransform();
  if constexpr (std::is_same_v<To, llvm::ConstantInt>) {
    if (State.Active && State.Field && State.CGM) {
      C = convertConstantForStorageOrder(*State.CGM, State.Field->getType(), C);
      State.Active = false;
      State.SuppressLegacyCasts = 2;
    }
  }

  if constexpr (std::is_same_v<To, llvm::ConstantInt> ||
                std::is_same_v<To, llvm::ConstantFP>) {
    if (State.SuppressLegacyCasts != 0) {
      --State.SuppressLegacyCasts;
      if (State.SuppressLegacyCasts == 0)
        clearPendingConstantTransform();
      return nullptr;
    }
  }

  return llvm::dyn_cast<To>(C);
}

} // namespace clang::CodeGen::scalar_storage_order_detail

#endif // LLVM_CLANG_LIB_CODEGEN_SCALARSTORAGEORDERCONSTANT_H
