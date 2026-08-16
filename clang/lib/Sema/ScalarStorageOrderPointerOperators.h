//===-- ScalarStorageOrderPointerOperators.h - SSO operators ----*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Preserve attributed typedef sugar at the three pointer-operator boundaries
// that otherwise canonicalize opposite scalar-storage-order views of one record.
// The one-shot macro interpositions below activate only at the corresponding
// Sema method definition and remove themselves immediately after the relevant
// expression has been checked.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_CLANG_LIB_SEMA_SCALARSTORAGEORDERPOINTEROPERATORS_H
#define LLVM_CLANG_LIB_SEMA_SCALARSTORAGEORDERPOINTEROPERATORS_H

namespace clang::scalar_storage_order_detail {

inline bool haveIncompatibleScalarStorageOrderPointerTargets(
    const ASTContext &Context, QualType LHS, QualType RHS) {
  const auto *LP = LHS->getAs<PointerType>();
  const auto *RP = RHS->getAs<PointerType>();
  if (!LP || !RP)
    return false;
  return haveIncompatibleScalarStorageOrder(
      Context, LP->getPointeeType(), RP->getPointeeType());
}

template <typename ArithConvKindT>
inline QualType scalarStorageOrderConditionalConversions(
    Sema &S, ExprResult &LHS, ExprResult &RHS, SourceLocation QuestionLoc,
    ArithConvKindT Kind) {
  QualType LHSType = LHS.get()->getType();
  QualType RHSType = RHS.get()->getType();
  if (!S.getLangOpts().CPlusPlus &&
      haveIncompatibleScalarStorageOrderPointerTargets(S.Context, LHSType,
                                                       RHSType)) {
    S.Diag(QuestionLoc, diag::err_typecheck_cond_incompatible_operands)
        << LHSType << RHSType << LHS.get()->getSourceRange()
        << RHS.get()->getSourceRange();
    // CheckConditionalOperands tests invalid operands immediately after this
    // call, giving the incompatibility the same early-return behavior as the
    // direct implementation would have.
    LHS = ExprError();
    return QualType();
  }
  return S.UsualArithmeticConversions(LHS, RHS, QuestionLoc, Kind);
}

} // namespace clang::scalar_storage_order_detail

// Diagnose the original pointer types once, before CheckCompareOperands starts
// canonicalizing and converting them. The wrapped function receives Expr*
// arguments, while the enclosing method still owns the original ExprResults
// named LHS and RHS; use those results for typedef-preserving type recovery and
// for diagnoseDistinctPointerComparison.
#pragma push_macro("diagnoseTautologicalComparison")
#undef diagnoseTautologicalComparison
#define diagnoseTautologicalComparison(S, LocArg, LHSExpr, RHSExpr, OpcArg)   \
  _Pragma("pop_macro(\"diagnoseTautologicalComparison\")")              \
  (::clang::scalar_storage_order_detail::                                    \
           haveIncompatibleScalarStorageOrderPointerTargets(                 \
               (S).Context, LHS.get()->getType(), RHS.get()->getType())       \
       ? (diagnoseDistinctPointerComparison((S), (LocArg), LHS, RHS,          \
                                             /*IsError=*/false),               \
          void())                                                            \
       : void(),                                                             \
   diagnoseTautologicalComparison((S), (LocArg), (LHSExpr), (RHSExpr),       \
                                  (OpcArg)))
#pragma push_macro("diagnoseTautologicalComparison")
#undef diagnoseTautologicalComparison

#pragma push_macro("CheckCompareOperands")
#undef CheckCompareOperands
#define CheckCompareOperands                                                 \
  _Pragma("pop_macro(\"diagnoseTautologicalComparison\")")              \
  _Pragma("pop_macro(\"CheckCompareOperands\")") CheckCompareOperands

// Activate the subtraction diagnostic only after the pointer-pointer branch
// declares rpointee. Emitting the existing hard error is sufficient to reject
// the expression while leaving the established recovery path intact.
#pragma push_macro("getLangOpts")
#undef getLangOpts
#define getLangOpts()                                                        \
  _Pragma("pop_macro(\"getLangOpts\")")                                 \
  ((::clang::scalar_storage_order_detail::                                   \
            haveIncompatibleScalarStorageOrderPointerTargets(                \
                Context, LHS.get()->getType(), RHS.get()->getType())          \
        ? (diagnosePointerIncompatibility(*this, Loc, LHS.get(), RHS.get()),  \
           void())                                                           \
        : void()),                                                           \
   getLangOpts())
#pragma push_macro("getLangOpts")
#undef getLangOpts

#pragma push_macro("rpointee")
#undef rpointee
#define rpointee                                                             \
  _Pragma("pop_macro(\"getLangOpts\")")                                  \
  _Pragma("pop_macro(\"rpointee\")") rpointee
#pragma push_macro("rpointee")
#undef rpointee

#pragma push_macro("CheckSubtractionOperands")
#undef CheckSubtractionOperands
#define CheckSubtractionOperands                                             \
  _Pragma("pop_macro(\"rpointee\")")                                    \
  _Pragma("pop_macro(\"CheckSubtractionOperands\")")                    \
      CheckSubtractionOperands

// Conditional operands reach UsualArithmeticConversions before the pointer
// cases. Preserve the original typedef views there and make the immediately
// following invalid-operand check return from CheckConditionalOperands.
#pragma push_macro("UsualArithmeticConversions")
#undef UsualArithmeticConversions
#define UsualArithmeticConversions(LHS, RHS, Loc, Kind)                      \
  _Pragma("pop_macro(\"UsualArithmeticConversions\")")                  \
  ::clang::scalar_storage_order_detail::                                     \
      scalarStorageOrderConditionalConversions(*this, (LHS), (RHS), (Loc),   \
                                               (Kind))
#pragma push_macro("UsualArithmeticConversions")
#undef UsualArithmeticConversions

#pragma push_macro("CheckConditionalOperands")
#undef CheckConditionalOperands
#define CheckConditionalOperands                                             \
  _Pragma("pop_macro(\"UsualArithmeticConversions\")")                  \
  _Pragma("pop_macro(\"CheckConditionalOperands\")")                    \
      CheckConditionalOperands

#endif // LLVM_CLANG_LIB_SEMA_SCALARSTORAGEORDERPOINTEROPERATORS_H
