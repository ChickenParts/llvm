//===--- SemaDecl.cpp - Semantic Analysis for Declarations ----------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// The main implementation remains in SemaDecl.inc. The narrowly scoped hook
// below applies the command-line scalar-storage-order default before the
// existing pragma machinery and then checks union type-punning compatibility.
//
//===----------------------------------------------------------------------===//

#include "TypeLocBuilder.h"
#include "clang/AST/ASTConsumer.h"
#include "clang/AST/ASTContext.h"
#include "clang/AST/ASTLambda.h"
#include "clang/AST/Attr.h"
#include "clang/AST/CXXInheritance.h"
#include "clang/AST/CharUnits.h"
#include "clang/AST/Decl.h"
#include "clang/AST/DeclCXX.h"
#include "clang/AST/DeclObjC.h"
#include "clang/AST/DeclTemplate.h"
#include "clang/AST/EvaluatedExprVisitor.h"
#include "clang/AST/Expr.h"
#include "clang/AST/ExprCXX.h"
#include "clang/AST/MangleNumberingContext.h"
#include "clang/AST/NonTrivialTypeVisitor.h"
#include "clang/AST/Randstruct.h"
#include "clang/AST/ScalarStorageOrder.h"
#include "clang/AST/StmtCXX.h"
#include "clang/AST/Type.h"
#include "clang/Basic/Builtins.h"
#include "clang/Basic/DiagnosticComment.h"
#include "clang/Basic/DiagnosticSema.h"
#include "clang/Basic/HLSLRuntime.h"
#include "clang/Basic/PartialDiagnostic.h"
#include "clang/Basic/SourceManager.h"
#include "clang/Basic/TargetInfo.h"
#include "clang/Lex/HeaderSearch.h"
#include "clang/Lex/Lexer.h"
#include "clang/Lex/ModuleLoader.h"
#include "clang/Lex/Preprocessor.h"
#include "clang/Sema/CXXFieldCollector.h"
#include "clang/Sema/DeclSpec.h"
#include "clang/Sema/DelayedDiagnostic.h"
#include "clang/Sema/Initialization.h"
#include "clang/Sema/Lookup.h"
#include "clang/Sema/ParsedTemplate.h"
#include "clang/Sema/Scope.h"
#include "clang/Sema/ScopeInfo.h"
#include "clang/Sema/Sema.h"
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
#include "llvm/Support/ErrorHandling.h"
#include "llvm/Support/SaveAndRestore.h"
#include "llvm/TargetParser/Triple.h"
#include <algorithm>
#include <cstring>
#include <optional>
#include <unordered_map>

namespace clang::scalar_storage_order_detail {

inline bool recordUsesBigEndianStorage(const ASTContext &Context,
                                       const RecordDecl *Record) {
  if (const auto *Attr =
          Record ? Record->getAttr<ScalarStorageOrderAttr>() : nullptr)
    return Attr->getScalarStorageOrder() == ScalarStorageOrderAttr::BigEndian;
  return Context.getTargetInfo().isBigEndian();
}

inline const RecordDecl *getAggregateElementRecord(QualType Type) {
  while (!Type.isNull()) {
    if (const auto *Atomic = Type->getAs<AtomicType>()) {
      Type = Atomic->getValueType();
      continue;
    }
    if (const auto *Array = Type->getAsArrayTypeUnsafe()) {
      Type = Array->getElementType();
      continue;
    }
    break;
  }
  return Type.isNull() ? nullptr : Type->getAsRecordDecl();
}

inline void diagnoseScalarStorageOrderUnionTypePunning(Sema &S,
                                                       RecordDecl *Record) {
  if (!Record || !Record->isUnion() || S.getLangOpts().CPlusPlus)
    return;

  const bool UnionIsBigEndian =
      recordUsesBigEndianStorage(S.Context, Record);
  for (const FieldDecl *Field : Record->fields()) {
    const RecordDecl *ElementRecord =
        getAggregateElementRecord(Field->getType());
    if (!ElementRecord ||
        recordUsesBigEndianStorage(S.Context, ElementRecord) ==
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

} // namespace clang::scalar_storage_order_detail

#define AddScalarStorageOrderAttrForRecord(Record)                            \
  ::clang::scalar_storage_order_detail::finishScalarStorageOrderRecord(       \
      *this, Record)

#include "SemaDecl.inc"

#undef AddScalarStorageOrderAttrForRecord
