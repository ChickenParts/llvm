//===--- CGDebugInfo.cpp - Emit Debug Information for a Module ------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// The preserved implementation is in CGDebugInfo.inc. The helpers below clone
// only the debug type leaves used by affected fields, allowing ordinary and
// reverse-order aggregates to coexist without changing Clang's canonical type
// cache. Attributed typedef views receive a private non-ODR record composite
// whose member leaves reflect that immediate view.
//
//===----------------------------------------------------------------------===//

#include "CGDebugInfo.h"
#include "CGBlocks.h"
#include "CGCXXABI.h"
#include "CGObjCRuntime.h"
#include "CGRecordLayout.h"
#include "CodeGenFunction.h"
#include "CodeGenModule.h"
#include "ConstantEmitter.h"
#include "TargetInfo.h"
#include "clang/AST/ASTContext.h"
#include "clang/AST/Attr.h"
#include "clang/AST/DeclCXX.h"
#include "clang/AST/DeclFriend.h"
#include "clang/AST/DeclObjC.h"
#include "clang/AST/DeclTemplate.h"
#include "clang/AST/Expr.h"
#include "clang/AST/LambdaCapture.h"
#include "clang/AST/RecordLayout.h"
#include "clang/AST/RecursiveASTVisitor.h"
#include "clang/AST/ScalarStorageOrder.h"
#include "clang/AST/VTableBuilder.h"
#include "clang/Basic/CodeGenOptions.h"
#include "clang/Basic/SourceManager.h"
#include "clang/Basic/Version.h"
#include "clang/CodeGen/ModuleBuilder.h"
#include "clang/Frontend/FrontendOptions.h"
#include "clang/Lex/HeaderSearchOptions.h"
#include "clang/Lex/ModuleMap.h"
#include "clang/Lex/PreprocessorOptions.h"
#include "llvm/ADT/DenseSet.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/ADT/StringExtras.h"
#include "llvm/BinaryFormat/Dwarf.h"
#include "llvm/IR/Constants.h"
#include "llvm/IR/DIBuilder.h"
#include "llvm/IR/DataLayout.h"
#include "llvm/IR/DebugInfoMetadata.h"
#include "llvm/IR/DerivedTypes.h"
#include "llvm/IR/Instruction.h"
#include "llvm/IR/Instructions.h"
#include "llvm/IR/Intrinsics.h"
#include "llvm/IR/Metadata.h"
#include "llvm/IR/Module.h"
#include "llvm/Support/MD5.h"
#include "llvm/Support/Path.h"
#include "llvm/Support/SHA1.h"
#include "llvm/Support/SHA256.h"
#include "llvm/Support/TimeProfiler.h"
#include <cstdint>
#include <optional>

using namespace clang;
using namespace clang::CodeGen;

namespace {

static llvm::DINode::DIFlags
replaceDebugEndianFlag(llvm::DINode::DIFlags Flags,
                       llvm::DINode::DIFlags EndianFlag) {
  Flags &= ~(llvm::DINode::FlagBigEndian | llvm::DINode::FlagLittleEndian);
  return Flags | EndianFlag;
}

static llvm::DIType *cloneDebugTypeWithEndian(llvm::DIBuilder &DBuilder,
                                              llvm::DIType *DebugType,
                                              llvm::DINode::DIFlags EndianFlag) {
  if (!DebugType)
    return nullptr;

  if (auto *Fixed = llvm::dyn_cast<llvm::DIFixedPointType>(DebugType)) {
    llvm::DINode::DIFlags Flags =
        replaceDebugEndianFlag(Fixed->getFlags(), EndianFlag);
    switch (Fixed->getKind()) {
    case llvm::DIFixedPointType::FixedPointBinary:
      return DBuilder.createBinaryFixedPointType(
          Fixed->getName(), Fixed->getSizeInBits(), Fixed->getAlignInBits(),
          Fixed->getEncoding(), Flags, Fixed->getFactor());
    case llvm::DIFixedPointType::FixedPointDecimal:
      return DBuilder.createDecimalFixedPointType(
          Fixed->getName(), Fixed->getSizeInBits(), Fixed->getAlignInBits(),
          Fixed->getEncoding(), Flags, Fixed->getFactor());
    case llvm::DIFixedPointType::FixedPointRational:
      return DBuilder.createRationalFixedPointType(
          Fixed->getName(), Fixed->getSizeInBits(), Fixed->getAlignInBits(),
          Fixed->getEncoding(), Flags, Fixed->getNumerator(),
          Fixed->getDenominator());
    }
    llvm_unreachable("unknown fixed-point debug type");
  }

  if (auto *Basic = llvm::dyn_cast<llvm::DIBasicType>(DebugType)) {
    return DBuilder.createBasicType(
        Basic->getName(), Basic->getSizeInBits(), Basic->getEncoding(),
        replaceDebugEndianFlag(Basic->getFlags(), EndianFlag),
        Basic->getNumExtraInhabitants(), Basic->getDataSizeInBits());
  }

  if (auto *Derived = llvm::dyn_cast<llvm::DIDerivedType>(DebugType)) {
    llvm::DIType *Base = Derived->getBaseType();
    if (!Base)
      return DebugType;

    llvm::DIType *EndianBase =
        cloneDebugTypeWithEndian(DBuilder, Base, EndianFlag);
    switch (Derived->getTag()) {
    case llvm::dwarf::DW_TAG_typedef:
      return DBuilder.createTypedef(
          EndianBase, Derived->getName(), Derived->getFile(),
          Derived->getLine(), Derived->getScope(), Derived->getAlignInBits(),
          Derived->getFlags(), Derived->getAnnotations());
    case llvm::dwarf::DW_TAG_const_type:
    case llvm::dwarf::DW_TAG_volatile_type:
    case llvm::dwarf::DW_TAG_restrict_type:
    case llvm::dwarf::DW_TAG_atomic_type:
      return DBuilder.createQualifiedType(Derived->getTag(), EndianBase);
    default:
      return DebugType;
    }
  }

  if (auto *Composite = llvm::dyn_cast<llvm::DICompositeType>(DebugType)) {
    if (Composite->getTag() == llvm::dwarf::DW_TAG_enumeration_type) {
      // Enumerations are arithmetic scalar leaves, but unlike ordinary integer
      // types they are represented by DICompositeType. Give an endian-adjusted
      // enum a private distinct node with no ODR identifier; retaining the
      // canonical identifier would allow type-unit uniquing to merge native and
      // reverse-order views back into one signature.
      return llvm::DICompositeType::getDistinct(
          Composite->getContext(), Composite->getTag(), Composite->getName(),
          Composite->getFile(), Composite->getLine(), Composite->getScope(),
          Composite->getBaseType(), Composite->getSizeInBits(),
          Composite->getAlignInBits(), Composite->getOffsetInBits(),
          replaceDebugEndianFlag(Composite->getFlags(), EndianFlag),
          Composite->getElements(), Composite->getRuntimeLang(),
          Composite->getEnumKind(), Composite->getVTableHolder(),
          /*TemplateParams=*/nullptr, /*Identifier=*/"");
    }

    // LLVM models vectors as array-shaped DICompositeType nodes carrying
    // DIFlagVector. Vectors are not affected by scalar_storage_order, so do not
    // recurse through their element type merely because the DWARF tag happens
    // to be DW_TAG_array_type.
    if ((Composite->getFlags() & llvm::DINode::FlagVector) != 0)
      return DebugType;

    if (Composite->getTag() != llvm::dwarf::DW_TAG_array_type)
      return DebugType;

    // LLVM models vectors as array composites carrying DIFlagVector. GCC's
    // scalar_storage_order explicitly excludes vectors, so their element debug
    // type must retain the target's native endianity even inside a typedef view
    // whose arithmetic scalar members are cloned with the opposite order.
    if (Composite->getFlags() & llvm::DINode::FlagVector)
      return DebugType;

    llvm::DIType *EndianElement = cloneDebugTypeWithEndian(
        DBuilder, Composite->getBaseType(), EndianFlag);
    return DBuilder.createArrayType(
        Composite->getSizeInBits(), Composite->getAlignInBits(),
        EndianElement, Composite->getElements());
  }

  return DebugType;
}

static llvm::DIDerivedType *
cloneDerivedDebugTypeWithBase(llvm::DIDerivedType *Derived,
                              llvm::Metadata *Scope, llvm::DIType *Base) {
  return llvm::DIDerivedType::get(
      Derived->getContext(), Derived->getTag(), Derived->getRawName(),
      Derived->getFile(), Derived->getLine(), Scope, Base,
      Derived->getRawSizeInBits(), Derived->getAlignInBits(),
      Derived->getRawOffsetInBits(), Derived->getDWARFAddressSpace(),
      Derived->getPtrAuthData(), Derived->getFlags(), Derived->getExtraData(),
      Derived->getRawAnnotations());
}

static llvm::DICompositeType *cloneRecordCompositeWithEndian(
    llvm::DIBuilder &DBuilder, llvm::DICompositeType *Composite,
    llvm::DINode::DIFlags EndianFlag) {
  if (!Composite || Composite->isForwardDecl())
    return Composite;

  const unsigned Tag = Composite->getTag();
  if (Tag != llvm::dwarf::DW_TAG_structure_type &&
      Tag != llvm::dwarf::DW_TAG_class_type &&
      Tag != llvm::dwarf::DW_TAG_union_type)
    return Composite;

  // A scalar_storage_order typedef is a C-family extension; do not reuse the
  // original record's identifier or canonical composite. The temporary gives
  // cloned members the correct parent in the cyclic metadata graph.
  llvm::DICompositeType *View = DBuilder.createReplaceableCompositeType(
      Tag, Composite->getName(), Composite->getScope(), Composite->getFile(),
      Composite->getLine(), Composite->getRuntimeLang(),
      Composite->getSizeInBits(), Composite->getAlignInBits(),
      Composite->getFlags(), /*UniqueIdentifier=*/"",
      Composite->getAnnotations(), Composite->getEnumKind());

  llvm::SmallVector<llvm::Metadata *, 16> Elements;
  Elements.reserve(Composite->getElements().size());
  for (llvm::DINode *Element : Composite->getElements()) {
    auto *Member = llvm::dyn_cast<llvm::DIDerivedType>(Element);
    if (!Member || Member->getTag() != llvm::dwarf::DW_TAG_member ||
        !Member->getBaseType()) {
      Elements.push_back(Element);
      continue;
    }

    llvm::DIType *Base =
        cloneDebugTypeWithEndian(DBuilder, Member->getBaseType(), EndianFlag);
    Elements.push_back(cloneDerivedDebugTypeWithBase(Member, View, Base));
  }

  llvm::DINodeArray MemberArray = DBuilder.getOrCreateArray(Elements);
  DBuilder.replaceArrays(View, MemberArray);
  if (View->isTemporary())
    View = llvm::MDNode::replaceWithPermanent(llvm::TempDICompositeType(View));
  return View;
}

static llvm::DIType *cloneRecordViewDebugType(
    llvm::DIBuilder &DBuilder, llvm::DIType *DebugType,
    llvm::DINode::DIFlags EndianFlag) {
  if (auto *Composite = llvm::dyn_cast_or_null<llvm::DICompositeType>(DebugType))
    return cloneRecordCompositeWithEndian(DBuilder, Composite, EndianFlag);

  auto *Derived = llvm::dyn_cast_or_null<llvm::DIDerivedType>(DebugType);
  if (!Derived || !Derived->getBaseType())
    return DebugType;

  switch (Derived->getTag()) {
  case llvm::dwarf::DW_TAG_typedef:
  case llvm::dwarf::DW_TAG_const_type:
  case llvm::dwarf::DW_TAG_volatile_type:
  case llvm::dwarf::DW_TAG_restrict_type:
  case llvm::dwarf::DW_TAG_atomic_type: {
    llvm::DIType *Base = cloneRecordViewDebugType(
        DBuilder, Derived->getBaseType(), EndianFlag);
    return cloneDerivedDebugTypeWithBase(Derived, Derived->getScope(), Base);
  }
  default:
    return DebugType;
  }
}

static llvm::DIType *applyScalarStorageOrderTypedefDebugType(
    llvm::DIBuilder &DBuilder, const ASTContext &Context,
    const TypedefNameDecl *Typedef, llvm::DIType *Underlying) {
  const auto *Attr =
      Typedef ? Typedef->getAttr<ScalarStorageOrderAttr>() : nullptr;
  if (!Attr || !Underlying)
    return Underlying;

  QualType UnderlyingType = Typedef->getUnderlyingType();
  if (!getScalarStorageOrderRecord(Context, UnderlyingType))
    return Underlying;

  const bool DesiredBigEndian =
      Attr->getScalarStorageOrder() == ScalarStorageOrderAttr::BigEndian;
  const bool UnderlyingBigEndian =
      scalarStorageOrderUsesBigEndian(Context, UnderlyingType);
  if (DesiredBigEndian == UnderlyingBigEndian)
    return Underlying;

  // Native views strip an inherited endianity flag; reverse views replace it.
  llvm::DINode::DIFlags EndianFlag = llvm::DINode::FlagZero;
  if (DesiredBigEndian != Context.getTargetInfo().isBigEndian())
    EndianFlag = DesiredBigEndian ? llvm::DINode::FlagBigEndian
                                  : llvm::DINode::FlagLittleEndian;
  return cloneRecordViewDebugType(DBuilder, Underlying, EndianFlag);
}

static llvm::DIType *applyScalarStorageOrderDebugType(
    llvm::DIBuilder &DBuilder, const ASTContext &Context, QualType FieldType,
    const RecordDecl *Record, llvm::DIType *DebugType) {
  if (!Record || !isScalarStorageOrderAffectedType(FieldType))
    return DebugType;

  QualType RecordType = Context.getCanonicalTagType(Record);
  if (!hasReverseScalarStorageOrder(Context, RecordType))
    return DebugType;

  llvm::DINode::DIFlags EndianFlag =
      scalarStorageOrderUsesBigEndian(Context, RecordType)
          ? llvm::DINode::FlagBigEndian
          : llvm::DINode::FlagLittleEndian;
  return cloneDebugTypeWithEndian(DBuilder, DebugType, EndianFlag);
}

} // namespace

// Populate four getOrCreateType states in reverse chronological order:
// original after createInlinedSubprogram, transformed inside createFieldType,
// original inside the separator helper, and transformed inside
// createBitFieldType. Each function-name trigger consumes one prepared state.
#pragma push_macro("getOrCreateType")
#undef getOrCreateType
#define getOrCreateType(Type, Unit)                                          \
  applyScalarStorageOrderDebugType(                                          \
      DBuilder, CGM.getContext(), Type, RD, getOrCreateType(Type, Unit))
#pragma push_macro("getOrCreateType")
#undef getOrCreateType
#pragma push_macro("getOrCreateType")
#undef getOrCreateType
#define getOrCreateType(Type, Unit)                                          \
  applyScalarStorageOrderDebugType(                                          \
      DBuilder, CGM.getContext(), Type, RD, getOrCreateType(Type, Unit))
#pragma push_macro("getOrCreateType")
#undef getOrCreateType

// Scope a fifth transformation to CreateType(TypedefType). It sits above the
// four field-generation states on the macro stack, is activated at the unique
// preceding getAccessFlag definition, and is removed at getDwarfCC before any
// record-field hook is reached.
#pragma push_macro("getOrCreateType")
#undef getOrCreateType
#define getOrCreateType(Type, Unit)                                          \
  applyScalarStorageOrderTypedefDebugType(                                   \
      DBuilder, CGM.getContext(), Ty->getDecl(),                             \
      getOrCreateType(Type, Unit))
#pragma push_macro("getOrCreateType")
#undef getOrCreateType

#pragma push_macro("getAccessFlag")
#undef getAccessFlag
#define getAccessFlag(...)                                                   \
  _Pragma("pop_macro(\"getOrCreateType\")")                              \
  _Pragma("pop_macro(\"getAccessFlag\")") getAccessFlag(__VA_ARGS__)

#pragma push_macro("getDwarfCC")
#undef getDwarfCC
#define getDwarfCC(...)                                                      \
  _Pragma("pop_macro(\"getOrCreateType\")")                              \
  _Pragma("pop_macro(\"getDwarfCC\")") getDwarfCC(__VA_ARGS__)

#pragma push_macro("createBitFieldType")
#undef createBitFieldType
#define createBitFieldType                                                   \
  _Pragma("pop_macro(\"getOrCreateType\")")                              \
  _Pragma("pop_macro(\"createBitFieldType\")")                          \
      createBitFieldType

#pragma push_macro("createBitFieldSeparatorIfNeeded")
#undef createBitFieldSeparatorIfNeeded
#define createBitFieldSeparatorIfNeeded                                     \
  _Pragma("pop_macro(\"getOrCreateType\")")                              \
  _Pragma("pop_macro(\"createBitFieldSeparatorIfNeeded\")")             \
      createBitFieldSeparatorIfNeeded

#pragma push_macro("createFieldType")
#undef createFieldType
#define createFieldType                                                      \
  _Pragma("pop_macro(\"getOrCreateType\")")                              \
  _Pragma("pop_macro(\"createFieldType\")")                             \
      createFieldType

#pragma push_macro("createInlinedSubprogram")
#undef createInlinedSubprogram
#define createInlinedSubprogram                                              \
  _Pragma("pop_macro(\"getOrCreateType\")")                              \
  _Pragma("pop_macro(\"createInlinedSubprogram\")")                     \
      createInlinedSubprogram

#include "CGDebugInfo.inc"

#undef createInlinedSubprogram
#undef createFieldType
#undef createBitFieldSeparatorIfNeeded
#undef createBitFieldType
#undef getDwarfCC
#undef getAccessFlag
#undef getOrCreateType
