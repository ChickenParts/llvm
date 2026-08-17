//===-- ScalarStorageOrderDecl.h - SSO declaration hooks --------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_CLANG_LIB_SEMA_SCALARSTORAGEORDERDECL_H
#define LLVM_CLANG_LIB_SEMA_SCALARSTORAGEORDERDECL_H

#include "clang/AST/ASTContext.h"
#include "clang/AST/Attr.h"
#include "clang/AST/Decl.h"
#include "clang/AST/Expr.h"
#include "clang/AST/ScalarStorageOrder.h"
#include "clang/AST/Type.h"
#include "clang/Basic/DiagnosticSema.h"
#include "clang/Basic/LangOptions.h"
#include "clang/Sema/Scope.h"
#include "clang/Sema/Sema.h"
#include "llvm/Support/ErrorHandling.h"
#include <algorithm>
#include <optional>

namespace clang::scalar_storage_order_detail {

inline void diagnoseScalarStorageOrderUnionTypePunning(Sema &S,
                                                       RecordDecl *Record) {
  if (!Record || !Record->isUnion() || S.getLangOpts().CPlusPlus)
    return;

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

inline const Expr *findNonConstantScalarStorageOrderPointerAfterUpdate(
    Sema &S, QualType Type, const Expr *Base, const Expr *Update,
    bool InReverseRecord) {
  Update = getScalarStorageOrderInitializer(Update);
  if (!Update || isa<NoInitExpr>(Update))
    return findNonConstantScalarStorageOrderPointer(S, Type, Base,
                                                    InReverseRecord);
  if (isa<ImplicitValueInitExpr>(Update))
    return nullptr;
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
        declaresSameEntity(BaseList->getInitializedFieldInUnion(), UpdateField))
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

inline bool haveIncompatibleScalarStorageOrderType(ASTContext &Context,
                                                   QualType NewType,
                                                   QualType OldType) {
  if (NewType.isNull() || OldType.isNull())
    return false;
  if (haveIncompatibleScalarStorageOrder(Context, NewType, OldType))
    return true;

  if (const auto *NewAtomic = NewType->getAs<AtomicType>()) {
    const auto *OldAtomic = OldType->getAs<AtomicType>();
    return OldAtomic && haveIncompatibleScalarStorageOrderType(
                            Context, NewAtomic->getValueType(),
                            OldAtomic->getValueType());
  }

  if (const auto *NewPointer = NewType->getAs<PointerType>()) {
    const auto *OldPointer = OldType->getAs<PointerType>();
    return OldPointer && haveIncompatibleScalarStorageOrderType(
                             Context, NewPointer->getPointeeType(),
                             OldPointer->getPointeeType());
  }

  if (const auto *NewBlock = NewType->getAs<BlockPointerType>()) {
    const auto *OldBlock = OldType->getAs<BlockPointerType>();
    return OldBlock && haveIncompatibleScalarStorageOrderType(
                           Context, NewBlock->getPointeeType(),
                           OldBlock->getPointeeType());
  }

  if (const ArrayType *NewArray = Context.getAsArrayType(NewType)) {
    const ArrayType *OldArray = Context.getAsArrayType(OldType);
    return OldArray && haveIncompatibleScalarStorageOrderType(
                           Context, NewArray->getElementType(),
                           OldArray->getElementType());
  }

  if (const auto *NewFunction = NewType->getAs<FunctionProtoType>()) {
    const auto *OldFunction = OldType->getAs<FunctionProtoType>();
    if (!OldFunction)
      return false;
    if (haveIncompatibleScalarStorageOrderType(
            Context, NewFunction->getReturnType(),
            OldFunction->getReturnType()))
      return true;
    if (NewFunction->getNumParams() != OldFunction->getNumParams())
      return false;
    for (unsigned I = 0; I != NewFunction->getNumParams(); ++I)
      if (haveIncompatibleScalarStorageOrderType(
              Context, NewFunction->getParamType(I),
              OldFunction->getParamType(I)))
        return true;
    return false;
  }

  if (const auto *NewFunction = NewType->getAs<FunctionNoProtoType>()) {
    const auto *OldFunction = OldType->getAs<FunctionNoProtoType>();
    return OldFunction && haveIncompatibleScalarStorageOrderType(
                              Context, NewFunction->getReturnType(),
                              OldFunction->getReturnType());
  }

  return false;
}

inline bool haveIncompatibleScalarStorageOrderFunctionDecls(
    Sema &S, const FunctionDecl *New, const FunctionDecl *Old) {
  if (!New || !Old || S.getLangOpts().CPlusPlus)
    return false;

  if (haveIncompatibleScalarStorageOrderType(
          S.Context, New->getReturnType(), Old->getReturnType()))
    return true;

  if (!New->hasPrototype() || !Old->hasPrototype() ||
      New->getNumParams() != Old->getNumParams())
    return false;

  for (unsigned I = 0; I != New->getNumParams(); ++I)
    if (haveIncompatibleScalarStorageOrderType(
            S.Context, New->getParamDecl(I)->getOriginalType(),
            Old->getParamDecl(I)->getOriginalType()))
      return true;
  return false;
}

inline bool mergeScalarStorageOrderFunctionDecl(
    Sema &S, FunctionDecl *New, NamedDecl *&OldD, Scope *Scope,
    bool MergeTypeWithOld, bool NewDeclIsDefn) {
  FunctionDecl *Old = OldD ? OldD->getAsFunction() : nullptr;
  if (haveIncompatibleScalarStorageOrderFunctionDecls(S, New, Old)) {
    S.Diag(New->getLocation(), diag::err_conflicting_types)
        << New->getDeclName();
    S.Diag(Old->getLocation(), diag::note_previous_declaration);
    return true;
  }
  return S.MergeFunctionDecl(New, OldD, Scope, MergeTypeWithOld,
                             NewDeclIsDefn);
}

} // namespace clang::scalar_storage_order_detail

#endif // LLVM_CLANG_LIB_SEMA_SCALARSTORAGEORDERDECL_H
