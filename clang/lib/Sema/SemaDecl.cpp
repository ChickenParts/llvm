//===--- SemaDecl.cpp - Semantic Analysis for Declarations -----------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// The upstream-sized implementation remains in SemaDecl.inc. Keep the
// scalar_storage_order declaration hooks in focused companion headers so they
// can preserve attributed typedef sugar without duplicating or rewriting the
// surrounding declaration machinery.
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
#include "ScalarStorageOrderDecl.h"
#include "ScalarStorageOrderVarDecl.h"
#include "ScalarStorageOrderTypedefDecl.h"

#define AddScalarStorageOrderAttrForRecord(Record)                           \
  ::clang::scalar_storage_order_detail::finishScalarStorageOrderRecord(      \
      *this, Record)

// CheckCompleteVariableDeclaration has a single early CUDA() call immediately
// after its invalid-declaration guard. Activate a one-shot wrapper at the
// function definition and consume it at that call, keeping every other CUDA()
// use in SemaDecl.inc untouched.
#pragma push_macro("CUDA")
#undef CUDA
#define CUDA()                                                               \
  _Pragma("pop_macro(\"CUDA\")")                                         \
      (::clang::scalar_storage_order_detail::                                \
           diagnoseScalarStorageOrderStaticPointerInitializer(*this, var),   \
       CUDA())
#pragma push_macro("CUDA")
#undef CUDA

#pragma push_macro("CheckCompleteVariableDeclaration")
#undef CheckCompleteVariableDeclaration
#define CheckCompleteVariableDeclaration                                    \
  _Pragma("pop_macro(\"CUDA\")")                                         \
  _Pragma("pop_macro(\"CheckCompleteVariableDeclaration\")")             \
      CheckCompleteVariableDeclaration

// Leave the real Sema::isIncompatibleTypedef definition untouched. The first
// MergeTypedefNameDecl occurrence is its later function definition; use that
// source point to activate the attributed-typedef compatibility wrapper for
// the call within the merge body. The self-reference in this function-like
// macro is not recursively expanded, so the ordinary member call stays inside
// Sema while the added predicate remains a focused free helper.
#pragma push_macro("isIncompatibleTypedef")
#undef isIncompatibleTypedef
#define isIncompatibleTypedef(...)                                           \
  (::clang::scalar_storage_order_detail::                                    \
       diagnoseIncompatibleScalarStorageOrderTypedef(*this, __VA_ARGS__) ||  \
   isIncompatibleTypedef(__VA_ARGS__))
#pragma push_macro("isIncompatibleTypedef")
#undef isIncompatibleTypedef

#pragma push_macro("MergeTypedefNameDecl")
#undef MergeTypedefNameDecl
#define MergeTypedefNameDecl                                                 \
  _Pragma("pop_macro(\"isIncompatibleTypedef\")")                        \
  _Pragma("pop_macro(\"MergeTypedefNameDecl\")")                        \
      MergeTypedefNameDecl

// Leave the real Sema::MergeVarDeclTypes definition untouched. The first
// MergeVarDecl occurrence is the later function definition; activate the
// typedef-aware wrapper there so every subsequent variable merge is checked
// before canonicalization erases scalar-order views.
#pragma push_macro("MergeVarDeclTypes")
#undef MergeVarDeclTypes
#define MergeVarDeclTypes(...)                                               \
  ::clang::scalar_storage_order_detail::                                     \
      mergeScalarStorageOrderVarDeclTypes(*this, __VA_ARGS__)
#pragma push_macro("MergeVarDeclTypes")
#undef MergeVarDeclTypes

#pragma push_macro("MergeVarDecl")
#undef MergeVarDecl
#define MergeVarDecl(...)                                                    \
  _Pragma("pop_macro(\"MergeVarDeclTypes\")")                            \
  _Pragma("pop_macro(\"MergeVarDecl\")")                                \
      MergeVarDecl(__VA_ARGS__)

// Leave the real Sema::MergeFunctionDecl definition untouched. At the later
// MergeCompatibleFunctionDecls definition, restore a wrapper for all subsequent
// calls so opposite-order typedef views are checked before ordinary Clang type
// canonicalization erases the distinction.
#pragma push_macro("MergeFunctionDecl")
#undef MergeFunctionDecl
#define MergeFunctionDecl(...)                                               \
  ::clang::scalar_storage_order_detail::                                     \
      mergeScalarStorageOrderFunctionDecl(*this, __VA_ARGS__)
#pragma push_macro("MergeFunctionDecl")
#undef MergeFunctionDecl

#pragma push_macro("MergeCompatibleFunctionDecls")
#undef MergeCompatibleFunctionDecls
#define MergeCompatibleFunctionDecls                                        \
  _Pragma("pop_macro(\"MergeFunctionDecl\")")                            \
  _Pragma("pop_macro(\"MergeCompatibleFunctionDecls\")")                \
      MergeCompatibleFunctionDecls

#include "SemaDecl.inc"

#undef MergeFunctionDecl
#pragma pop_macro("MergeFunctionDecl")
#undef MergeVarDeclTypes
#pragma pop_macro("MergeVarDeclTypes")
#undef isIncompatibleTypedef
#pragma pop_macro("isIncompatibleTypedef")
#undef AddScalarStorageOrderAttrForRecord
