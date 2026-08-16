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
// Typedef views are scoped by the wrapper around ConstStructBuilder. That keeps
// the destination QualType, including outer typedef sugar, available while the
// shared RecordDecl layout is populated.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_CLANG_LIB_CODEGEN_SCALARSTORAGEORDERCONSTANT_H
#define LLVM_CLANG_LIB_CODEGEN_SCALARSTORAGEORDERCONSTANT_H

#include "CGRecordLayout.h"
#include "ConstantEmitter.h"
#include "clang/AST/Attr.h"
#include "clang/AST/ScalarStorageOrder.h"
#include "llvm/ADT/ArrayRef.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/Analysis/ConstantFolding.h"
#include "llvm/IR/Constants.h"
#include "llvm/IR/DataLayout.h"
#include "llvm/IR/DerivedTypes.h"
#include <cassert>
#include <cstdint>

namespace clang::CodeGen::scalar_storage_order_detail {

struct ConstantAggregateViewState {
  CodeGenModule *CGM = nullptr;
  QualType ObjectType;
};

inline ConstantAggregateViewState &constantAggregateViewState() {
  static thread_local ConstantAggregateViewState State;
  return State;
}

class ScopedConstantAggregateView {
  ConstantAggregateViewState Previous;

public:
  ScopedConstantAggregateView(CodeGenModule &CGM, QualType ObjectType)
      : Previous(constantAggregateViewState()) {
    constantAggregateViewState() = {&CGM, ObjectType};
  }

  ~ScopedConstantAggregateView() {
    constantAggregateViewState() = Previous;
  }
};

inline QualType getConstantAggregateObjectType(CodeGenModule &CGM,
                                               const RecordDecl *Record) {
  if (!Record)
    return QualType();

  const ConstantAggregateViewState &State = constantAggregateViewState();
  if (State.CGM == &CGM && !State.ObjectType.isNull()) {
    const RecordDecl *ViewRecord =
        getScalarStorageOrderRecord(CGM.getContext(), State.ObjectType);
    if (ViewRecord &&
        ViewRecord->getCanonicalDecl() == Record->getCanonicalDecl())
      return State.ObjectType;
  }

  return CGM.getContext().getCanonicalTagType(Record);
}

inline bool constantRecordLayoutUsesBigEndian(const ASTContext &Context,
                                              const RecordDecl *Record) {
  if (const auto *Attr =
          Record ? Record->getAttr<ScalarStorageOrderAttr>() : nullptr)
    return Attr->getScalarStorageOrder() == ScalarStorageOrderAttr::BigEndian;
  return Context.getTargetInfo().isBigEndian();
}

inline bool hasReverseOrder(CodeGenModule &CGM, const RecordDecl *Record) {
  QualType ObjectType = getConstantAggregateObjectType(CGM, Record);
  return !ObjectType.isNull() &&
         hasReverseScalarStorageOrder(CGM.getContext(), ObjectType);
}

inline CGBitFieldInfo
getConstantBitFieldInfo(CodeGenModule &CGM, const RecordDecl *Record,
                        const CGBitFieldInfo &RawInfo) {
  CGBitFieldInfo Info = RawInfo;
  QualType ObjectType = getConstantAggregateObjectType(CGM, Record);
  if (ObjectType.isNull())
    return Info;

  const bool DesiredBigEndian =
      scalarStorageOrderUsesBigEndian(CGM.getContext(), ObjectType);
  if (DesiredBigEndian !=
      constantRecordLayoutUsesBigEndian(CGM.getContext(), Record))
    Info.Offset = Info.StorageSize - (Info.Offset + Info.Size);
  return Info;
}

inline llvm::Constant *convertConstantForStorageOrder(CodeGenModule &CGM,
                                                      QualType Ty,
                                                      llvm::Constant *C);

inline llvm::Constant *getAggregateElement(llvm::Constant *C, unsigned I) {
  if (auto *CDS = llvm::dyn_cast<llvm::ConstantDataSequential>(C))
    return CDS->getElementAsConstant(I);
  return C->getAggregateElement(I);
}

/// Padded scalar representations can change the LLVM constant element type
/// while retaining the exact C object layout. For example, x86_fp80 occupies
/// 12 or 16 bytes in memory, and reverse-order emission represents those bytes
/// as i96 or i128 so the padding participates in the reversal. Rebuild an
/// aggregate only when the replacement has identical size, alignment, and (for
/// structures) member offsets. This prevents ConstantArray/ConstantStruct from
/// asserting on type-mismatched elements without permitting a layout change.
inline bool haveEquivalentAggregateLayout(CodeGenModule &CGM,
                                          llvm::Type *Original,
                                          llvm::Type *Replacement) {
  if (Original == Replacement)
    return true;

  const llvm::DataLayout &DL = CGM.getDataLayout();
  if (DL.getTypeAllocSize(Original) != DL.getTypeAllocSize(Replacement) ||
      DL.getABITypeAlign(Original) != DL.getABITypeAlign(Replacement))
    return false;

  auto *OriginalStruct = llvm::dyn_cast<llvm::StructType>(Original);
  auto *ReplacementStruct = llvm::dyn_cast<llvm::StructType>(Replacement);
  if (!OriginalStruct || !ReplacementStruct)
    return !OriginalStruct && !ReplacementStruct;
  if (OriginalStruct->isOpaque() || ReplacementStruct->isOpaque() ||
      OriginalStruct->getNumElements() != ReplacementStruct->getNumElements())
    return false;

  const llvm::StructLayout *OriginalLayout =
      DL.getStructLayout(OriginalStruct);
  const llvm::StructLayout *ReplacementLayout =
      DL.getStructLayout(ReplacementStruct);
  for (unsigned I = 0; I != OriginalStruct->getNumElements(); ++I)
    if (OriginalLayout->getElementOffset(I) !=
        ReplacementLayout->getElementOffset(I))
      return false;
  return true;
}

inline llvm::Constant *
rebuildArrayConstant(CodeGenModule &CGM, llvm::ArrayType *OriginalType,
                     llvm::ArrayRef<llvm::Constant *> Elements) {
  if (!OriginalType || OriginalType->getNumElements() != Elements.size())
    return nullptr;
  if (Elements.empty())
    return llvm::ConstantArray::get(OriginalType, Elements);

  llvm::Type *ElementType = Elements.front()->getType();
  for (llvm::Constant *Element : Elements)
    if (!Element || Element->getType() != ElementType)
      return nullptr;

  llvm::ArrayType *ReplacementType = OriginalType;
  if (ElementType != OriginalType->getElementType()) {
    ReplacementType =
        llvm::ArrayType::get(ElementType, OriginalType->getNumElements());
    if (!haveEquivalentAggregateLayout(CGM, OriginalType, ReplacementType))
      return nullptr;
  }
  return llvm::ConstantArray::get(ReplacementType, Elements);
}

inline llvm::Constant *
rebuildStructConstant(CodeGenModule &CGM, llvm::StructType *OriginalType,
                      llvm::ArrayRef<llvm::Constant *> Elements) {
  if (!OriginalType || OriginalType->isOpaque() ||
      OriginalType->getNumElements() != Elements.size())
    return nullptr;

  llvm::SmallVector<llvm::Type *, 8> ElementTypes;
  ElementTypes.reserve(Elements.size());
  bool Changed = false;
  for (unsigned I = 0; I != Elements.size(); ++I) {
    llvm::Constant *Element = Elements[I];
    if (!Element)
      return nullptr;
    llvm::Type *ElementType = Element->getType();
    ElementTypes.push_back(ElementType);
    Changed |= ElementType != OriginalType->getElementType(I);
  }

  llvm::StructType *ReplacementType = OriginalType;
  if (Changed) {
    ReplacementType = llvm::StructType::get(
        CGM.getLLVMContext(), ElementTypes, OriginalType->isPacked());
    if (!haveEquivalentAggregateLayout(CGM, OriginalType, ReplacementType))
      return nullptr;
  }
  return llvm::ConstantStruct::get(ReplacementType, Elements);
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
  if (llvm::Constant *Converted =
          rebuildArrayConstant(CGM, LLArray, Elements))
    return Converted;
  return C;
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
  if (llvm::Constant *Converted =
          rebuildStructConstant(CGM, ST, Elements))
    return Converted;
  return C;
}

inline llvm::Constant *convertPaddedFloatingConstant(
    CodeGenModule &CGM, QualType Ty, llvm::ConstantFP *CFP) {
  llvm::APInt Value = CFP->getValueAPF().bitcastToAPInt();
  const unsigned ValueBits = Value.getBitWidth();
  const unsigned StorageBits = CGM.getContext().getTypeSize(Ty);
  if (StorageBits <= ValueBits)
    return nullptr;
  if (ValueBits % 8 != 0 || StorageBits % 8 != 0)
    return nullptr;

  // Place the semantic bits in their native object position, zeroing padding,
  // then reverse the complete object. For x86_fp80 on x86-64 this reverses all
  // 16 bytes, matching GCC's static object representation rather than merely
  // applying bswap.i80 to the ten semantic bytes.
  Value = Value.zext(StorageBits);
  if (CGM.getDataLayout().isBigEndian())
    Value <<= StorageBits - ValueBits;
  Value = reverseConstantBytes(Value);
  return llvm::ConstantInt::get(CGM.getLLVMContext(), Value);
}

inline llvm::Constant *convertAtomicConstant(CodeGenModule &CGM,
                                             const AtomicType *AT,
                                             llvm::Constant *C) {
  QualType ValueTy = AT->getValueType();
  if (C->isNullValue() || llvm::isa<llvm::UndefValue>(C) ||
      llvm::isa<llvm::PoisonValue>(C))
    return C;

  // Complex values are two independently converted scalar components; never
  // reverse the complete object and exchange the real and imaginary halves.
  if (const auto *CT = ValueTy->getAs<ComplexType>()) {
    if (auto *ST = llvm::dyn_cast<llvm::StructType>(C->getType())) {
      if (ST->getNumElements() == 0)
        return C;
      llvm::Constant *Value = getAggregateElement(C, 0);
      if (!Value)
        return C;
      llvm::SmallVector<llvm::Constant *, 4> Elements;
      Elements.reserve(ST->getNumElements());
      Elements.push_back(convertComplexConstant(CGM, CT, Value));
      for (unsigned I = 1; I != ST->getNumElements(); ++I) {
        llvm::Constant *Padding = getAggregateElement(C, I);
        if (!Padding)
          return C;
        Elements.push_back(Padding);
      }
      if (llvm::Constant *Converted =
              rebuildStructConstant(CGM, ST, Elements))
        return Converted;
      return C;
    }
    return convertComplexConstant(CGM, CT, C);
  }

  // Scalar atomic modes, including a padded floating mode, are one object for
  // storage-order purposes. Fold the complete constant object to an integer so
  // padding is included in the byte reversal.
  QualType AtomicTy(AT, 0);
  const unsigned StorageBits = CGM.getContext().getTypeSize(AtomicTy);
  if (StorageBits > 8 && StorageBits % 8 == 0) {
    llvm::IntegerType *StorageType =
        llvm::IntegerType::get(CGM.getLLVMContext(), StorageBits);
    if (auto *Folded = llvm::dyn_cast_if_present<llvm::ConstantInt>(
            llvm::ConstantFoldLoadFromConst(
                C, StorageType, llvm::APInt::getZero(32),
                CGM.getDataLayout())))
      return llvm::ConstantInt::get(
          CGM.getLLVMContext(), reverseConstantBytes(Folded->getValue()));
  }

  return convertConstantForStorageOrder(CGM, ValueTy, C);
}

inline llvm::Constant *convertBitIntConstant(CodeGenModule &CGM, QualType Ty,
                                             llvm::Constant *C) {
  // GCC reverses the complete scalar storage mode, not just the declared
  // precision. Thus _BitInt(24) uses a 32-bit byte swap and _BitInt(40) uses a
  // 64-bit byte swap, including the sign/zero-extension padding that ordinary
  // memory lowering places around the value.
  const unsigned StorageBits = CGM.getContext().getTypeSize(Ty);
  if (StorageBits <= 8 || StorageBits % 8 != 0)
    return C;

  llvm::Type *StorageType =
      llvm::IntegerType::get(CGM.getLLVMContext(), StorageBits);
  llvm::ConstantInt *CI = llvm::dyn_cast<llvm::ConstantInt>(C);
  if (!CI || CI->getBitWidth() != StorageBits) {
    llvm::Constant *Folded = llvm::ConstantFoldLoadFromConst(
        C, StorageType, llvm::APInt::getZero(32), CGM.getDataLayout());
    CI = llvm::dyn_cast_if_present<llvm::ConstantInt>(Folded);
  }
  if (!CI)
    return C;

  llvm::APInt Value = CI->getValue().zextOrTrunc(StorageBits);
  return llvm::ConstantInt::get(CGM.getLLVMContext(),
                                reverseConstantBytes(Value));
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
    if (llvm::Constant *Padded =
            convertPaddedFloatingConstant(CGM, Ty, CFP))
      return Padded;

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

} // namespace clang::CodeGen::scalar_storage_order_detail

#endif // LLVM_CLANG_LIB_CODEGEN_SCALARSTORAGEORDERCONSTANT_H
