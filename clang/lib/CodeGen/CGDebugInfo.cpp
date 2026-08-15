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
// cache.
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
    if (Composite->getTag() != llvm::dwarf::DW_TAG_array_type)
      return DebugType;

    llvm::DIType *EndianElement = cloneDebugTypeWithEndian(
        DBuilder, Composite->getBaseType(), EndianFlag);
    return DBuilder.createArrayType(
        Composite->getSizeInBits(), Composite->getAlignInBits(),
        EndianElement, Composite->getElements());
  }

  return DebugType;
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
#undef getOrCreateType
