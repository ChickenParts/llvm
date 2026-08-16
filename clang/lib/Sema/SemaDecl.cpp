//===--- SemaDecl.cpp - Semantic Analysis for Declarations ----------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// The main implementation remains in SemaDecl.inc. The narrowly scoped hooks
// below apply the command-line scalar-storage-order default, check union
// type-punning compatibility, and preserve GCC's static-initializer rules.
//
//===----------------------------------------------------------------------===//

#include "TypeLocBuilder.h"
#include "clang/AST/ASTConsumer.h"
#include "clang/AST/ASTContext.h"
#include "clang/AST/ASTLambda.h"
#include "clang/AST/CXXInheritance.h"
#include "clang/AST/CharUnits.h"
#include "clang/AST/Decl.h"
#include "clang/AST/DeclCXX.h"
#include "clang/AST/DeclObjC.h"
#include "clang/AST/DeclTemplate.h"
#include "clang/AST/EvaluatedExprVisitor.h"
#include "clang/AST/Expr.h"
#include "clang/AST/ExprCXX.h"
#include "clang/AST/ExprObjC.h"
#include "clang/AST/MangleNumberingContext.h"
#include "clang/AST/NonTrivialTypeVisitor.h"
#include "clang/AST/Randstruct.h"
#include "clang/AST/StmtCXX.h"
#include "clang/AST/Type.h"
#include "clang/Basic/Builtins.h"
#include "clang/Basic/DiagnosticComment.h"
#include "clang/Basic/HLSLRuntime.h"
#include "clang/Basic/PartialDiagnostic.h"
#include "clang/Basic/SourceManager.h"
#include "clang/Basic/TargetInfo.h"
#include "clang/Lex/HeaderSearch.h" // TODO: Sema shouldn't depend on Lex
#include "clang/Lex/Lexer.h" // TODO: Extract static functions to fix layering.
#include "clang/Lex/ModuleLoader.h" // TODO: Sema shouldn't depend on Lex
#include "clang/Lex/Preprocessor.h" // Included for isCodeCompletionEnabled()
#include "clang/Sema/CXXFieldCollector.h"
#include "clang/Sema/DeclSpec.h"
#include "clang/Sema/DelayedDiagnostic.h"
#include "clang/Sema/Initialization.h"
#include "clang/Sema/Lookup.h"
#include "clang/Sema/ParsedTemplate.h"
#include "clang/Sema/Scope.h"
#include "clang/Sema/ScopeInfo.h"
#include "clang/Sema/SemaAMDGPU.h"
#include "clang/Sema/SemaARM.h"
#include "clang/Sema/SemaCUDA.h"
#include "clang/Sema/SemaHLSL.h"
#include "clang/Sema/SemaInternal.h"
#include "clang/Sema/SemaObjC.h"
#include "clang/Sema/SemaOpenACC.h"
#include "clang/Sema/SemaOpenMP.h"
#include "clang/Sema/SemaPPC.h"
#include "clang/Sema/SemaRISCV.h"
#include "clang/Sema/SemaSYCL.h"
#include "clang/Sema/SemaSwift.h"
#include "clang/Sema/SemaWasm.h"
#include "clang/Sema/Template.h"
#include "llvm/ADT/ArrayRef.h"
#include "llvm/ADT/STLForwardCompat.h"
#include "llvm/ADT/ScopeExit.h"
#include "llvm/ADT/SmallPtrSet.h"
#include "llvm/ADT/SmallString.h"
#include "llvm/ADT/StringExtras.h"
#include "llvm/ADT/StringRef.h"
#include "llvm/Support/SaveAndRestore.h"
#include "llvm/TargetParser/Triple.h"
#include <algorithm>
#include <cstring>
#include <optional>
#include <unordered_map>
#include "clang/Sema/AttrParsedAttrImpl.inc"
#include "clang/Basic/BuiltinTraits.inc"
#include "clang/AST/Attr.h"
#include "clang/AST/ScalarStorageOrder.h"
#include "clang/Basic/DiagnosticSema.h"
#include "clang/Sema/Sema.h"
#include "llvm/Support/ErrorHandling.h"

namespace clang::scalar_storage_order_detail {

inline void diagnoseScalarStorageOrderUnionTypePunning(Sema &S,
                                                       RecordDecl *Record) {
  if (!Record || !Record->isUnion() || S.getLangOpts().CPlusPlus)
    return;

  // The union itself has no surrounding typedef view while its definition is
  // being completed, so its effective order comes from the just-attached
  // RecordDecl attribute (or the target default). Field types, however, must
  // retain typedef sugar: two fields can name opposite-order views of the same
  // underlying RecordDecl.
  QualType UnionType = S.Context.getCanonicalTagType(Record);
  const bool UnionIsBigEndian =
      scalarStorageOrderUsesBigEndian(S.Context, UnionType);

  for (const FieldDecl *Field : Record->fields()) {
    QualType FieldType = Field->getType();
    if (!getScalarStorageOrderRecord(S.Context, FieldType) ||
        scalarStorageOrderUsesBigEndian(S.Context, FieldType) ==
            UnionIsBigEndian)
      continue;

    S.Diag(Field->getLocation(),
           diag::warn_scalar_storage_order_type_punning);
  }
}

inline std::optional<ScalarStorageOrderAttr::ScalarStorageOrderType>
getCommandLineScalarStorageOrder(const LangOptions &LangOpts) {
  // GCC accepts -fsso-struct only for C-family modes whose aggregate semantics
  // are C-compatible. In particular, the option must not silently alter C++
  // class layout or member access.
  if (LangOpts.CPlusPlus)
    return std::nullopt;

  switch (LangOpts.getScalarStorageOrder()) {
  case ScalarStorageOrderKind::Native:
    return std::nullopt;
  case ScalarStorageOrderKind::BigEndian:
    return ScalarStorageOrderAttr::BigEndian;
  case ScalarStorageOrderKind::LittleEndian:
    return ScalarStorageOrderAttr::LittleEndian;
  }
  llvm_unreachable("invalid scalar storage order option");
}

inline void finishScalarStorageOrderRecord(Sema &S, RecordDecl *Record) {
  // A pragma overrides -fsso-struct. The pragma's `default` spelling clears
  // ScalarStorageOrderDefault, which intentionally exposes the command-line
  // default again rather than forcing native order.
  const auto SavedPragmaDefault = S.ScalarStorageOrderDefault;
  if (!SavedPragmaDefault)
    S.ScalarStorageOrderDefault =
        getCommandLineScalarStorageOrder(S.getLangOpts());

  S.AddScalarStorageOrderAttrForRecord(Record);
  S.ScalarStorageOrderDefault = SavedPragmaDefault;

  diagnoseScalarStorageOrderUnionTypePunning(S, Record);
}

inline const Expr *getScalarStorageOrderInitializer(const Expr *Init) {
  while (Init) {
    Init = Init->IgnoreParenImpCasts();

    if (const auto *CE = dyn_cast<ConstantExpr>(Init)) {
      Init = CE->getSubExpr();
      continue;
    }

    if (const auto *CLE = dyn_cast<CompoundLiteralExpr>(Init)) {
      Init = CLE->getInitializer();
      continue;
    }

    // DesignatedInitUpdateExpr carries two semantically relevant pieces: a
    // complete base value and an updater containing NoInitExpr placeholders for
    // subobjects that retain the base. Leave it intact so the recursive merge
    // below can distinguish inherited values from real overrides.
    break;
  }
  return Init;
}

inline const InitListExpr *getScalarStorageOrderInitList(const Expr *Init) {
  const auto *ILE =
      dyn_cast_or_null<InitListExpr>(getScalarStorageOrderInitializer(Init));
  if (!ILE)
    return nullptr;
  if (const InitListExpr *Semantic = ILE->getSemanticForm())
    return Semantic;
  return ILE;
}

inline const Expr *findNonConstantScalarStorageOrderPointer(
    Sema &S, QualType Type, const Expr *Init, bool InReverseRecord);

inline const Expr *getScalarStorageOrderArrayElement(const InitListExpr *ILE,
                                                     unsigned Index) {
  if (!ILE)
    return nullptr;
  if (Index < ILE->getNumInits())
    return ILE->getInit(Index);
  return ILE->getArrayFiller();
}

/// Examine the final value of a DesignatedInitUpdateExpr rather than treating
/// its base and updater as two independent initializers. A NoInitExpr in the
/// updater preserves the corresponding base subobject; every other updater
/// expression replaces it. This both catches inherited relocatable pointers and
/// accepts a base pointer that is subsequently overridden with null.
inline const Expr *findNonConstantScalarStorageOrderPointerAfterUpdate(
    Sema &S, QualType Type, const Expr *Base, const Expr *Update,
    bool InReverseRecord) {
  Update = getScalarStorageOrderInitializer(Update);
  if (!Update || isa<NoInitExpr>(Update))
    return findNonConstantScalarStorageOrderPointer(S, Type, Base,
                                                    InReverseRecord);
  if (isa<ImplicitValueInitExpr>(Update))
    return nullptr;

  // A nested designated update already contains the exact base that its
  // NoInitExpr entries refer to, so let the normal entry point merge it.
  if (isa<DesignatedInitUpdateExpr>(Update))
    return findNonConstantScalarStorageOrderPointer(S, Type, Update,
                                                    InReverseRecord);

  while (const auto *Atomic = Type->getAs<AtomicType>())
    Type = Atomic->getValueType();

  if (Type->isPointerType())
    return findNonConstantScalarStorageOrderPointer(S, Type, Update,
                                                    InReverseRecord);

  if (const ArrayType *Array = S.Context.getAsArrayType(Type)) {
    const InitListExpr *UpdateList = getScalarStorageOrderInitList(Update);
    if (!UpdateList)
      return findNonConstantScalarStorageOrderPointer(S, Type, Update,
                                                      InReverseRecord);

    const InitListExpr *BaseList = getScalarStorageOrderInitList(Base);
    const unsigned NumExplicit =
        std::max(BaseList ? BaseList->getNumInits() : 0U,
                 UpdateList->getNumInits());
    QualType ElementType = Array->getElementType();
    for (unsigned I = 0; I != NumExplicit; ++I)
      if (const Expr *Culprit =
              findNonConstantScalarStorageOrderPointerAfterUpdate(
                  S, ElementType,
                  getScalarStorageOrderArrayElement(BaseList, I),
                  getScalarStorageOrderArrayElement(UpdateList, I),
                  InReverseRecord))
        return Culprit;

    // Fillers describe all remaining elements. Checking the merged filler once
    // is sufficient regardless of the array bound.
    return findNonConstantScalarStorageOrderPointerAfterUpdate(
        S, ElementType, BaseList ? BaseList->getArrayFiller() : nullptr,
        UpdateList->getArrayFiller(), InReverseRecord);
  }

  const RecordDecl *Record = getScalarStorageOrderRecord(S.Context, Type);
  if (!Record)
    return findNonConstantScalarStorageOrderPointer(S, Type, Update,
                                                    InReverseRecord);

  const InitListExpr *UpdateList = getScalarStorageOrderInitList(Update);
  if (!UpdateList)
    return findNonConstantScalarStorageOrderPointer(S, Type, Update,
                                                    InReverseRecord);
  const InitListExpr *BaseList = getScalarStorageOrderInitList(Base);
  const bool ThisRecordIsReverse =
      hasReverseScalarStorageOrder(S.Context, Type);

  if (Record->isUnion()) {
    const FieldDecl *UpdateField = UpdateList->getInitializedFieldInUnion();
    if (!UpdateField || UpdateList->getNumInits() == 0 ||
        isa<NoInitExpr>(UpdateList->getInit(0)))
      return findNonConstantScalarStorageOrderPointer(S, Type, Base,
                                                      InReverseRecord);

    const Expr *BaseInit = nullptr;
    if (BaseList && BaseList->getNumInits() != 0 &&
        declaresSameEntity(BaseList->getInitializedFieldInUnion(),
                           UpdateField))
      BaseInit = BaseList->getInit(0);
    return findNonConstantScalarStorageOrderPointerAfterUpdate(
        S, UpdateField->getType(), BaseInit, UpdateList->getInit(0),
        ThisRecordIsReverse);
  }

  unsigned ElementNo = 0;
  for (const FieldDecl *Field : Record->fields()) {
    if (Field->isUnnamedBitField())
      continue;

    const Expr *BaseInit =
        BaseList && ElementNo < BaseList->getNumInits()
            ? BaseList->getInit(ElementNo)
            : nullptr;
    const Expr *UpdateInit =
        ElementNo < UpdateList->getNumInits()
            ? UpdateList->getInit(ElementNo)
            : nullptr;
    ++ElementNo;

    if (const Expr *Culprit =
            findNonConstantScalarStorageOrderPointerAfterUpdate(
                S, Field->getType(), BaseInit, UpdateInit,
                ThisRecordIsReverse))
      return Culprit;
  }
  return nullptr;
}

/// GCC deliberately leaves pointer fields in their native representation, but
/// rejects a non-null relocatable pointer in a static initializer for an
/// opposite-order aggregate. Such an initializer cannot be represented by its
/// constant scalar-storage-order path. Automatic initialization remains valid.
inline const Expr *findNonConstantScalarStorageOrderPointer(
    Sema &S, QualType Type, const Expr *Init, bool InReverseRecord) {
  if (!Init || Type.isNull())
    return nullptr;

  Init = getScalarStorageOrderInitializer(Init);
  if (!Init || isa<NoInitExpr>(Init) || isa<ImplicitValueInitExpr>(Init))
    return nullptr;

  if (const auto *DIE = dyn_cast<DesignatedInitUpdateExpr>(Init))
    return findNonConstantScalarStorageOrderPointerAfterUpdate(
        S, Type, DIE->getBase(), DIE->getUpdater(), InReverseRecord);

  while (const auto *Atomic = Type->getAs<AtomicType>())
    Type = Atomic->getValueType();

  if (Type->isPointerType()) {
    if (!InReverseRecord)
      return nullptr;
    return Init->isNullPointerConstant(
               S.Context, Expr::NPC_ValueDependentIsNull)
               ? nullptr
               : Init;
  }

  if (const ArrayType *Array = S.Context.getAsArrayType(Type)) {
    const InitListExpr *ILE = getScalarStorageOrderInitList(Init);
    if (!ILE)
      return nullptr;

    QualType ElementType = Array->getElementType();
    for (const Expr *ElementInit : ILE->inits())
      if (const Expr *Culprit = findNonConstantScalarStorageOrderPointer(
              S, ElementType, ElementInit, InReverseRecord))
        return Culprit;

    if (const Expr *Filler = ILE->getArrayFiller())
      return findNonConstantScalarStorageOrderPointer(
          S, ElementType, Filler, InReverseRecord);
    return nullptr;
  }

  const RecordDecl *Record = getScalarStorageOrderRecord(S.Context, Type);
  if (!Record)
    return nullptr;

  const InitListExpr *ILE = getScalarStorageOrderInitList(Init);
  if (!ILE)
    return nullptr;

  const bool ThisRecordIsReverse =
      hasReverseScalarStorageOrder(S.Context, Type);
  unsigned ElementNo = 0;
  for (const FieldDecl *Field : Record->fields()) {
    if (Record->isUnion() &&
        !declaresSameEntity(ILE->getInitializedFieldInUnion(), Field))
      continue;
    if (Field->isUnnamedBitField())
      continue;

    const Expr *FieldInit =
        ElementNo < ILE->getNumInits() ? ILE->getInit(ElementNo++) : nullptr;
    if (const Expr *Culprit = findNonConstantScalarStorageOrderPointer(
            S, Field->getType(), FieldInit, ThisRecordIsReverse))
      return Culprit;
  }

  return nullptr;
}

inline void diagnoseScalarStorageOrderStaticPointerInitializer(Sema &S,
                                                               VarDecl *Var) {
  if (!Var || S.getLangOpts().CPlusPlus || !Var->hasInit() ||
      !Var->hasGlobalStorage())
    return;

  if (const Expr *Culprit = findNonConstantScalarStorageOrderPointer(
          S, Var->getType(), Var->getInit(), /*InReverseRecord=*/false))
    S.Diag(Culprit->getExprLoc(), diag::err_init_element_not_constant)
        << Culprit->getSourceRange();
}

} // namespace clang::scalar_storage_order_detail

#define AddScalarStorageOrderAttrForRecord(Record)                            \
  ::clang::scalar_storage_order_detail::finishScalarStorageOrderRecord(       \
      *this, Record)

// CheckCompleteVariableDeclaration has a single early CUDA() call immediately
// after its invalid-declaration guard. Activate a one-shot wrapper at the
// function definition and consume it at that call, keeping every other CUDA()
// use in SemaDecl.inc untouched.
#pragma push_macro("CUDA")
#undef CUDA
#define CUDA()                                                               \
  _Pragma("pop_macro(\"CUDA\")")                                            \
      (::clang::scalar_storage_order_detail::                                \
           diagnoseScalarStorageOrderStaticPointerInitializer(*this, var),   \
       CUDA())
#pragma push_macro("CUDA")
#undef CUDA

#pragma push_macro("CheckCompleteVariableDeclaration")
#undef CheckCompleteVariableDeclaration
#define CheckCompleteVariableDeclaration                                     \
  _Pragma("pop_macro(\"CUDA\")")                                            \
  _Pragma("pop_macro(\"CheckCompleteVariableDeclaration\")")                \
      CheckCompleteVariableDeclaration

#include "SemaDecl.inc"

#undef CheckCompleteVariableDeclaration
#undef CUDA
#undef AddScalarStorageOrderAttrForRecord
