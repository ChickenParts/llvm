//===--- SemaExpr.cpp - Semantic Analysis for Expressions -----------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// The implementation is kept in SemaExpr.inc. Include all of its dependencies
// before defining the narrowly scoped aliases below, so no declaration in a
// header can be affected.
//
//===----------------------------------------------------------------------===//

#include "CheckExprLifetime.h"
#include "TreeTransform.h"
#include "UsedDeclVisitor.h"
#include "clang/AST/ASTConsumer.h"
#include "clang/AST/ASTContext.h"
#include "clang/AST/ASTDiagnostic.h"
#include "clang/AST/ASTLambda.h"
#include "clang/AST/ASTMutationListener.h"
#include "clang/AST/Attr.h"
#include "clang/AST/CXXInheritance.h"
#include "clang/AST/Decl.h"
#include "clang/AST/DeclObjC.h"
#include "clang/AST/DeclTemplate.h"
#include "clang/AST/DynamicRecursiveASTVisitor.h"
#include "clang/AST/EvaluatedExprVisitor.h"
#include "clang/AST/Expr.h"
#include "clang/AST/ExprCXX.h"
#include "clang/AST/ExprObjC.h"
#include "clang/AST/MangleNumberingContext.h"
#include "clang/AST/OperationKinds.h"
#include "clang/AST/StmtVisitor.h"
#include "clang/AST/Type.h"
#include "clang/AST/TypeLoc.h"
#include "clang/Basic/Builtins.h"
#include "clang/Basic/DiagnosticSema.h"
#include "clang/Basic/PartialDiagnostic.h"
#include "clang/Basic/SourceManager.h"
#include "clang/Basic/Specifiers.h"
#include "clang/Basic/TargetInfo.h"
#include "clang/Basic/TypeTraits.h"
#include "clang/Lex/LiteralSupport.h"
#include "clang/Lex/Preprocessor.h"
#include "clang/Sema/AnalysisBasedWarnings.h"
#include "clang/Sema/DeclSpec.h"
#include "clang/Sema/DelayedDiagnostic.h"
#include "clang/Sema/Designator.h"
#include "clang/Sema/EnterExpressionEvaluationContext.h"
#include "clang/Sema/Initialization.h"
#include "clang/Sema/Lookup.h"
#include "clang/Sema/Overload.h"
#include "clang/Sema/ParsedTemplate.h"
#include "clang/Sema/Scope.h"
#include "clang/Sema/ScopeInfo.h"
#include "clang/Sema/SemaARM.h"
#include "clang/Sema/SemaCUDA.h"
#include "clang/Sema/SemaFixItUtils.h"
#include "clang/Sema/SemaHLSL.h"
#include "clang/Sema/SemaObjC.h"
#include "clang/Sema/SemaOpenMP.h"
#include "clang/Sema/SemaPseudoObject.h"
#include "clang/Sema/Template.h"
#include "llvm/ADT/STLExtras.h"
#include "llvm/ADT/StringExtras.h"
#include "llvm/Support/ConvertUTF.h"
#include "llvm/Support/SaveAndRestore.h"
#include "llvm/Support/TimeProfiler.h"
#include "llvm/Support/TypeSize.h"
#include <limits>
#include <optional>

#include "ScalarStorageOrderSema.h"

// In the legacy helper definition, decltype(nullptr)() is parsed as an unnamed
// function-pointer parameter. At the expression call site it is a nullptr_t
// value, selecting the exact-match overload in ScalarStorageOrderSema.h. This
// leaves the large expression implementation intact while correcting pointer,
// vector, nested-record, scalar-array, and anonymous-field classification.
#define isReverseScalarStorageOrder(Ctx, E)                                  \
  scalarStorageOrderAddressCheck(Ctx, E, decltype(nullptr)())

// CheckAddressOfOperand contains the only ClassifyLValue call in this
// translation unit. Diagnose a whole affected array before normal lvalue
// classification; scalar leaves remain hard errors through the helper above.
#define ClassifyLValue(Ctx)                                                   \
  ClassifyLValue((                                                           \
      ::clang::scalar_storage_order_detail::diagnoseArrayAddress(            \
          *this, OpLoc, op),                                                 \
      (Ctx)))

// All array-to-pointer conversions in this implementation use the canonical
// three-argument ImpCastExprToType form. Interpose only that arity so affected
// arrays diagnose implicit address requests while every other overload is
// forwarded without extra work. The lambda evaluates the source expression
// exactly once.
#define SSO_DIAGNOSE_ARRAY_DECAY(E)                                          \
  ([&]() -> ::clang::Expr * {                                                \
    ::clang::Expr *SSOExpr = (E);                                            \
    ::clang::scalar_storage_order_detail::diagnoseArrayDecay(SSOExpr);       \
    return SSOExpr;                                                          \
  }())
#define SSO_IMPCAST_3(E, Ty, Kind)                                           \
  ImpCastExprToType(SSO_DIAGNOSE_ARRAY_DECAY(E), Ty, Kind)
#define SSO_IMPCAST_4(E, Ty, Kind, VK) ImpCastExprToType(E, Ty, Kind, VK)
#define SSO_IMPCAST_5(E, Ty, Kind, VK, BasePath)                             \
  ImpCastExprToType(E, Ty, Kind, VK, BasePath)
#define SSO_IMPCAST_6(E, Ty, Kind, VK, BasePath, CCK)                        \
  ImpCastExprToType(E, Ty, Kind, VK, BasePath, CCK)
#define SSO_SELECT_IMPCAST(_1, _2, _3, _4, _5, _6, NAME, ...) NAME
#define ImpCastExprToType(...)                                               \
  SSO_SELECT_IMPCAST(__VA_ARGS__, SSO_IMPCAST_6, SSO_IMPCAST_5,             \
                     SSO_IMPCAST_4, SSO_IMPCAST_3, SSO_UNUSED)(__VA_ARGS__)

// Preserve the existing pointer-compatibility result while adding GCC's
// target-relative scalar-storage-order warning. The legacy helper definition
// receives a function-pointer marker; expression calls receive nullptr_t and
// therefore select the exact-match overload in ScalarStorageOrderSema.h.
#define checkPointerTypesForAssignment(S, LHSType, RHSType, Loc)             \
  scalarStorageOrderPointerAssignmentCheck(                                  \
      S, LHSType, RHSType, Loc, decltype(nullptr)())

// Null pointer constants take a special path before the pointer-assignment
// helper is called. Record the source expression so explicit (void *)0 does not
// acquire the new warning. CheckPointerConversion has no definition in this
// translation unit, so this interposes only its two expression calls.
#define CheckPointerConversion(E, ...)                                       \
  ([&]() {                                                                   \
    ::clang::Expr *SSOExpr = (E);                                            \
    ::clang::scalar_storage_order_detail::notePointerConversion(*this,       \
                                                                 SSOExpr);   \
    return this->CheckPointerConversion(SSOExpr, __VA_ARGS__);               \
  }())

// CheckAssignmentConstraints canonicalizes both operands before comparing
// them. Arm a one-shot replacement only while the body of
// CheckSingleAssignmentConstraints is being preprocessed, so attributed
// typedef views are checked before that canonicalization. The replacement
// restores the original macro state at its first call.
#pragma push_macro("CheckAssignmentConstraints")
#undef CheckAssignmentConstraints
#define CheckAssignmentConstraints(...)                                      \
  _Pragma("pop_macro(\"CheckAssignmentConstraints\")")                    \
      ::clang::scalar_storage_order_detail::                                 \
          scalarStorageOrderAssignmentConstraints(*this, __VA_ARGS__)
#pragma push_macro("CheckAssignmentConstraints")
#undef CheckAssignmentConstraints

#pragma push_macro("CheckSingleAssignmentConstraints")
#undef CheckSingleAssignmentConstraints
#define CheckSingleAssignmentConstraints(...)                                \
  _Pragma("pop_macro(\"CheckAssignmentConstraints\")")                    \
  _Pragma("pop_macro(\"CheckSingleAssignmentConstraints\")")             \
      CheckSingleAssignmentConstraints(__VA_ARGS__)

using ::clang::scalar_storage_order_detail::scalarStorageOrderAddressCheck;
using ::clang::scalar_storage_order_detail::
    scalarStorageOrderPointerAssignmentCheck;

#include "SemaExpr.inc"

#undef CheckPointerConversion
#undef checkPointerTypesForAssignment
#undef ImpCastExprToType
#undef SSO_SELECT_IMPCAST
#undef SSO_IMPCAST_6
#undef SSO_IMPCAST_5
#undef SSO_IMPCAST_4
#undef SSO_IMPCAST_3
#undef SSO_DIAGNOSE_ARRAY_DECAY
#undef ClassifyLValue
#undef isReverseScalarStorageOrder
