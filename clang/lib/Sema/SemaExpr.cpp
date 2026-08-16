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
#include "clang/Basic/BuiltinTraits.h"
#include "clang/Basic/Builtins.h"
#include "clang/Basic/DiagnosticSema.h"
#include "clang/Basic/PartialDiagnostic.h"
#include "clang/Basic/SourceManager.h"
#include "clang/Basic/Specifiers.h"
#include "clang/Basic/TargetInfo.h"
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
#include "clang/Sema/SemaAMDGPU.h"
#include "clang/Sema/SemaARM.h"
#include "clang/Sema/SemaCUDA.h"
#include "clang/Sema/SemaFixItUtils.h"
#include "clang/Sema/SemaHLSL.h"
#include "clang/Sema/SemaObjC.h"
#include "clang/Sema/SemaOpenCL.h"
#include "clang/Sema/SemaOpenMP.h"
#include "clang/Sema/SemaPseudoObject.h"
#include "clang/Sema/Template.h"
#include "llvm/ADT/STLExtras.h"
#include "llvm/ADT/StringExtras.h"
#include "llvm/IR/DerivedTypes.h"
#include "llvm/Support/ConvertUTF.h"
#include "llvm/Support/SaveAndRestore.h"
#include "llvm/Support/TimeProfiler.h"
#include "llvm/Support/TypeSize.h"
#include <limits>
#include <optional>
#include "clang/AST/DeclNodes.inc"
#include "clang/AST/TypeNodes.inc"
#include "clang/Basic/OpenCLImageTypes.def"
#include "clang/Basic/OpenCLExtensionTypes.def"
#include "clang/Basic/AArch64ACLETypes.def"
#include "clang/Basic/PPCTypes.def"
#include "clang/Basic/RISCVVTypes.def"
#include "clang/Basic/WebAssemblyReferenceTypes.def"
#include "clang/Basic/AMDGPUTypes.def"
#include "clang/Basic/HLSLIntangibleTypes.def"
#include "clang/Basic/SPIRVTypes.def"
#include "clang/AST/BuiltinTypes.def"
#include "clang/Basic/OpenCLImageTypes.def"
#include "clang/Basic/OpenCLExtensionTypes.def"
#include "clang/Basic/AArch64ACLETypes.def"
#include "clang/Basic/PPCTypes.def"
#include "clang/Basic/RISCVVTypes.def"
#include "clang/Basic/WebAssemblyReferenceTypes.def"
#include "clang/Basic/AMDGPUTypes.def"
#include "clang/Basic/HLSLIntangibleTypes.def"
#include "clang/Basic/SPIRVTypes.def"
#include "clang/AST/BuiltinTypes.def"
#include "ScalarStorageOrderSema.h"


namespace clang::scalar_storage_order_detail {

struct ArraySubscriptConversionState {
  const Sema *SemaInstance = nullptr;
  unsigned Depth = 0;
};

inline ArraySubscriptConversionState &arraySubscriptConversionState() {
  static thread_local ArraySubscriptConversionState State;
  return State;
}

class ScopedArraySubscriptConversion {
  ArraySubscriptConversionState Previous;

public:
  explicit ScopedArraySubscriptConversion(Sema &S)
      : Previous(arraySubscriptConversionState()) {
    ArraySubscriptConversionState &State = arraySubscriptConversionState();
    if (State.SemaInstance == &S)
      ++State.Depth;
    else
      State = {&S, 1};
  }

  ~ScopedArraySubscriptConversion() {
    arraySubscriptConversionState() = Previous;
  }
};

inline bool isArraySubscriptConversion(const Sema &S) {
  const ArraySubscriptConversionState &State = arraySubscriptConversionState();
  return State.SemaInstance == &S && State.Depth != 0;
}

/// Diagnose observable decay of an affected array. The parser explicitly
/// scopes the two conversions used to build builtin subscripting, so this does
/// not need to infer future AST parents from adjacent source tokens.
inline void diagnoseArrayDecayOutsideSubscript(Sema &S, const Expr *E) {
  if (!E || !E->getType()->isArrayType() || isArraySubscriptConversion(S))
    return;

  if (classifyAddressOperand(S.Context, E) !=
      ScalarStorageOrderTypeClass::ScalarArray)
    return;

  S.Diag(E->getExprLoc(),
         diag::warn_typecheck_address_of_scalar_storage_order_array)
      << E->getSourceRange();
}

inline ExprResult
arraySubscriptDefaultFunctionArrayLvalueConversion(Sema &S, Expr *E) {
  ScopedArraySubscriptConversion Scope(S);
  return S.DefaultFunctionArrayLvalueConversion(E);
}

inline ExprResult arraySubscriptImpCastExprToType(Sema &S, Expr *E,
                                                  QualType Ty,
                                                  CastKind Kind) {
  ScopedArraySubscriptConversion Scope(S);
  return S.ImpCastExprToType(E, Ty, Kind);
}

/// Argument conversions are performed before the containing CallExpr exists,
/// but GatherArgumentsForCall already knows the resolved callee. Preserve that
/// semantic information across parameter copy-initialization so macro-expanded
/// builtins are recognized without guessing their spelling from source tokens.
struct CallArgumentConversionState {
  const Sema *SemaInstance = nullptr;
  const FunctionDecl *Callee = nullptr;
};

inline CallArgumentConversionState &callArgumentConversionState() {
  static thread_local CallArgumentConversionState State;
  return State;
}

class ScopedCallArgumentConversion {
  CallArgumentConversionState Previous;

public:
  ScopedCallArgumentConversion(Sema &S, const FunctionDecl *Callee)
      : Previous(callArgumentConversionState()) {
    callArgumentConversionState() = {&S, Callee};
  }

  ~ScopedCallArgumentConversion() {
    callArgumentConversionState() = Previous;
  }
};

inline bool isScalarStorageOrderBuiltin(const FunctionDecl *Callee) {
  if (!Callee)
    return false;
  if (const IdentifierInfo *II = Callee->getIdentifier())
    if (II->getName().starts_with("__builtin_"))
      return true;
  return Callee->getBuiltinID() != 0;
}

inline bool isScalarStorageOrderMallocLike(const FunctionDecl *Callee) {
  return Callee && Callee->hasAttr<RestrictAttr>();
}

inline const FunctionDecl *getScalarStorageOrderDirectCallee(const Expr *E) {
  E = E ? E->IgnoreParenImpCasts() : nullptr;
  if (const auto *Call = dyn_cast_or_null<CallExpr>(E))
    return Call->getDirectCallee();
  return nullptr;
}

/// Prefer semantic call information to the token fallback in
/// ScalarStorageOrderSema.h. Malloc-like calls are exempt only for assignment
/// and initialization; when one is itself a function argument or return value,
/// GCC still diagnoses the incompatible pointer order.
inline bool suppressSemanticPointerOrderDiagnostic(Sema &S, const Expr *RHS,
                                                   SourceLocation Loc) {
  if (consumeMatchingNullPointerConversion(S, Loc))
    return true;

  const CallArgumentConversionState &State = callArgumentConversionState();
  if (State.SemaInstance == &S)
    return isScalarStorageOrderBuiltin(State.Callee);

  const FunctionDecl *Callee = getScalarStorageOrderDirectCallee(RHS);
  if (isScalarStorageOrderBuiltin(Callee))
    return true;
  return !isReturnExpression(S.Context, Loc) &&
         isScalarStorageOrderMallocLike(Callee);
}

/// Preserve typedef sugar exactly as the shared helper does, while consulting
/// the resolved call state before emitting its pointer-order warning. Mark the
/// compatibility path as checked even when the warning is semantically exempt,
/// preventing the later canonicalized pointer helper from diagnosing it again.
inline AssignConvertType scalarStorageOrderAssignmentConstraintsWithCallee(
    Sema &S, QualType LHSType, ExprResult &RHS, CastKind &Kind,
    bool ConvertRHS) {
  QualType RHSType = RHS.get()->getType();

  if (!S.getLangOpts().CPlusPlus &&
      haveIncompatibleScalarStorageOrder(S.Context, LHSType, RHSType)) {
    Kind = CK_NoOp;
    return AssignConvertType::Incompatible;
  }

  const bool CheckPointers =
      LHSType->isPointerType() && RHSType->isPointerType();
  SourceLocation Loc = RHS.get()->getBeginLoc();
  if (CheckPointers &&
      !suppressSemanticPointerOrderDiagnostic(S, RHS.get(), Loc))
    diagnosePointerOrderMismatch(S, LHSType, RHSType, Loc);
  ScopedPointerOrderCheck Checked(S, Loc, CheckPointers);

  return S.CheckAssignmentConstraints(LHSType, RHS, Kind, ConvertRHS);
}

inline ExprResult performScalarStorageOrderCopyInitialization(
    Sema &S, const FunctionDecl *Callee, const InitializedEntity &Entity,
    SourceLocation EqualLoc, Expr *Init, bool TopLevelOfInitList,
    bool AllowExplicit) {
  ScopedCallArgumentConversion Scope(S, Callee);
  return S.PerformCopyInitialization(Entity, EqualLoc, Init,
                                     TopLevelOfInitList, AllowExplicit);
}

} // namespace clang::scalar_storage_order_detail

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

// DefaultFunctionArrayConversion is the semantic choke point for observable
// array decay. Scope a three-argument cast wrapper to that member function only;
// qualified calls in unrelated static helpers remain untouched.
#define SSO_DIAGNOSE_DEFAULT_ARRAY_DECAY(E)                                  \
  ([&]() -> ::clang::Expr * {                                                \
    ::clang::Expr *SSOExpr = (E);                                            \
    if (Diagnose)                                                            \
      ::clang::scalar_storage_order_detail::                                 \
          diagnoseArrayDecayOutsideSubscript(*this, SSOExpr);                \
    return SSOExpr;                                                          \
  }())

// Build the ImpCastExprToType macro stack in reverse source order. Successive
// pops while preprocessing SemaExpr.inc yield:
//   DefaultFunctionArrayConversion: diagnostic wrapper, then inactive;
//   CreateBuiltinArraySubscriptExpr: scoped-subscript wrapper, then inactive.
#pragma push_macro("ImpCastExprToType")
#undef ImpCastExprToType
#define ImpCastExprToType(E, Ty, Kind)                                       \
  ::clang::scalar_storage_order_detail::arraySubscriptImpCastExprToType(     \
      *this, E, Ty, Kind)
#pragma push_macro("ImpCastExprToType")
#undef ImpCastExprToType
#pragma push_macro("ImpCastExprToType")
#define ImpCastExprToType(E, Ty, Kind)                                       \
  this->ImpCastExprToType(SSO_DIAGNOSE_DEFAULT_ARRAY_DECAY(E), Ty, Kind)
#pragma push_macro("ImpCastExprToType")
#undef ImpCastExprToType

#pragma push_macro("DefaultFunctionArrayConversion")
#undef DefaultFunctionArrayConversion
#define DefaultFunctionArrayConversion                                      \
  _Pragma("pop_macro(\"ImpCastExprToType\")")                           \
  _Pragma("pop_macro(\"DefaultFunctionArrayConversion\")")              \
      DefaultFunctionArrayConversion

#pragma push_macro("CheckForNullPointerDereference")
#undef CheckForNullPointerDereference
#define CheckForNullPointerDereference                                      \
  _Pragma("pop_macro(\"ImpCastExprToType\")")                           \
  _Pragma("pop_macro(\"CheckForNullPointerDereference\")")              \
      CheckForNullPointerDereference

// Array-to-pointer conversion is an implementation detail of subscripting. For
// the exact lexical range containing CreateBuiltinArraySubscriptExpr, scope both
// direct casts and DefaultFunctionArrayLvalueConversion calls so the shared
// decay diagnostic recognizes and suppresses those internal conversions.
#pragma push_macro("DefaultFunctionArrayLvalueConversion")
#undef DefaultFunctionArrayLvalueConversion
#define DefaultFunctionArrayLvalueConversion(E)                             \
  ::clang::scalar_storage_order_detail::                                    \
      arraySubscriptDefaultFunctionArrayLvalueConversion(*this, E)
#pragma push_macro("DefaultFunctionArrayLvalueConversion")
#undef DefaultFunctionArrayLvalueConversion

#pragma push_macro("CheckAddressOfNoDeref")
#undef CheckAddressOfNoDeref
#define CheckAddressOfNoDeref                                               \
  _Pragma("pop_macro(\"ImpCastExprToType\")")                           \
  _Pragma("pop_macro(\"DefaultFunctionArrayLvalueConversion\")")        \
  _Pragma("pop_macro(\"CheckAddressOfNoDeref\")")                       \
      CheckAddressOfNoDeref

#pragma push_macro("CheckCXXDefaultArgExpr")
#undef CheckCXXDefaultArgExpr
#define CheckCXXDefaultArgExpr                                              \
  _Pragma("pop_macro(\"ImpCastExprToType\")")                           \
  _Pragma("pop_macro(\"DefaultFunctionArrayLvalueConversion\")")        \
  _Pragma("pop_macro(\"CheckCXXDefaultArgExpr\")")                      \
      CheckCXXDefaultArgExpr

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
          scalarStorageOrderAssignmentConstraintsWithCallee(*this,           \
                                                             __VA_ARGS__)
#pragma push_macro("CheckAssignmentConstraints")
#undef CheckAssignmentConstraints

#pragma push_macro("CheckSingleAssignmentConstraints")
#undef CheckSingleAssignmentConstraints
#define CheckSingleAssignmentConstraints(...)                                \
  _Pragma("pop_macro(\"CheckAssignmentConstraints\")")                    \
  _Pragma("pop_macro(\"CheckSingleAssignmentConstraints\")")             \
      CheckSingleAssignmentConstraints(__VA_ARGS__)

// Activate semantic callee tracking only inside GatherArgumentsForCall. The
// first marker restores the replacement immediately after the call from
// ConvertArgumentsForCall; the second marker removes it at the next function
// definition, so unrelated copy-initialization paths remain untouched.
#pragma push_macro("PerformCopyInitialization")
#undef PerformCopyInitialization
#define PerformCopyInitialization(Entity, EqualLoc, Init,                    \
                                  TopLevelOfInitList, AllowExplicit)          \
  ::clang::scalar_storage_order_detail::                                     \
      performScalarStorageOrderCopyInitialization(                           \
          *this, FDecl, Entity, EqualLoc, Init, TopLevelOfInitList,           \
          AllowExplicit)
#pragma push_macro("PerformCopyInitialization")
#undef PerformCopyInitialization

#pragma push_macro("GatherArgumentsForCall")
#undef GatherArgumentsForCall
#define GatherArgumentsForCall                                               \
  _Pragma("pop_macro(\"PerformCopyInitialization\")")                  \
  _Pragma("pop_macro(\"GatherArgumentsForCall\")")                    \
      GatherArgumentsForCall

#pragma push_macro("DiagnoseCalleeStaticArrayParam")
#undef DiagnoseCalleeStaticArrayParam
#define DiagnoseCalleeStaticArrayParam                                       \
  _Pragma("pop_macro(\"PerformCopyInitialization\")")                  \
  _Pragma("pop_macro(\"DiagnoseCalleeStaticArrayParam\")")            \
      DiagnoseCalleeStaticArrayParam

using ::clang::scalar_storage_order_detail::scalarStorageOrderAddressCheck;
using ::clang::scalar_storage_order_detail::
    scalarStorageOrderPointerAssignmentCheck;

#include "SemaExpr.inc"

#undef DiagnoseCalleeStaticArrayParam
#undef GatherArgumentsForCall
#undef PerformCopyInitialization
#undef CheckPointerConversion
#undef checkPointerTypesForAssignment
#undef ImpCastExprToType
#undef SSO_DIAGNOSE_DEFAULT_ARRAY_DECAY
#undef ClassifyLValue
#undef isReverseScalarStorageOrder
