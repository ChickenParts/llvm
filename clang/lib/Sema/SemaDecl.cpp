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
