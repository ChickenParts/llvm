//===-- ScalarStorageOrderSema.h - SSO expression diagnostics ---*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_CLANG_LIB_SEMA_SCALARSTORAGEORDERSEMA_H
#define LLVM_CLANG_LIB_SEMA_SCALARSTORAGEORDERSEMA_H

#include "clang/AST/ScalarStorageOrder.h"
#include "clang/Lex/Lexer.h"
#include <cstddef>
#include <optional>

// SemaExpr.cpp renames the legacy four-argument helper to the declaration
// below and appends decltype(nullptr)(). In a parameter list that spelling is
// adjusted to this function-pointer type; at a call site it is a nullptr_t
// value, selecting the exact-match overload in scalar_storage_order_detail.
using ScalarStorageOrderPointerAssignmentMarker = std::nullptr_t (*)();
static clang::AssignConvertType scalarStorageOrderPointerAssignmentCheck(
    clang::Sema &, clang::QualType, clang::QualType, clang::SourceLocation,
    ScalarStorageOrderPointerAssignmentMarker);

namespace clang::scalar_storage_order_detail {

// Lexer::findPreviousToken uses a raw lexer, which does not classify keywords.
// Accept both classified and raw spellings when finding a return operand.
inline bool isScalarStorageOrderReturnToken(const Token &Tok) {
  return Tok.is(tok::kw_return) ||
         (Tok.is(tok::raw_identifier) && Tok.getRawIdentifier() == "return");
}

/// The pointer-conversion compatibility layer exempts malloc-like calls for
/// assignment and initialization, but GCC still diagnoses those conversions
/// when the call is a return operand. The original helper recognized only an
/// immediately preceding `return` token, so harmless wrapping parentheses
/// accidentally enabled the malloc exemption.
inline bool isParenthesizedScalarStorageOrderReturn(
    const ASTContext &Context, SourceLocation Loc) {
  if (Loc.isInvalid())
    return false;

  const SourceManager &SM = Context.getSourceManager();
  const LangOptions &LangOpts = Context.getLangOpts();
  SourceLocation Cursor = SM.getExpansionLoc(Loc);

  // Only skip opening parentheses. Encountering any other token means the
  // expression is nested in another operation, where the direct-call malloc
  // exemption is either inapplicable or the outer conversion will diagnose.
  for (unsigned Count = 0; Count != 64 && Cursor.isValid(); ++Count) {
    std::optional<Token> Previous =
        Lexer::findPreviousToken(Cursor, SM, LangOpts,
                                 /*IncludeComments=*/false);
    if (!Previous)
      return false;
    if (isScalarStorageOrderReturnToken(*Previous))
      return true;
    if (!Previous->is(tok::l_paren))
      return false;
    Cursor = Previous->getLocation();
  }

  return false;
}


/// Return the field that introduced storage denoted by E. Indirect fields use
/// the final declaration in their chain, so an attribute on an anonymous
/// struct or union is handled while an attribute on its containing record does
/// not incorrectly propagate through the nested record.
inline const FieldDecl *getScalarStorageOrderField(const Expr *E) {
  E = E->IgnoreParenImpCasts();

  if (const auto *ME = dyn_cast<MemberExpr>(E)) {
    if (const auto *FD = dyn_cast<FieldDecl>(ME->getMemberDecl()))
      return FD;
    if (const auto *IFD = dyn_cast<IndirectFieldDecl>(ME->getMemberDecl()))
      return IFD->getAnonField();
    return nullptr;
  }

  if (const auto *ASE = dyn_cast<ArraySubscriptExpr>(E))
    return getScalarStorageOrderField(ASE->getBase());

  return nullptr;
}

/// Recover the immediate aggregate object used for a member access without
/// canonicalizing away an attributed typedef view. Nested records therefore
/// retain their own order instead of inheriting the order of an enclosing
/// aggregate. Anonymous-field access keeps using the anonymous record itself.
inline QualType getScalarStorageOrderObjectType(const ASTContext &Ctx,
                                                const Expr *E) {
  E = E->IgnoreParenImpCasts();

  if (const auto *ME = dyn_cast<MemberExpr>(E)) {
    if (const auto *IFD = dyn_cast<IndirectFieldDecl>(ME->getMemberDecl()))
      return IFD->getAnonField()->getType();

    if (!isa<FieldDecl>(ME->getMemberDecl()))
      return QualType();

    QualType BaseType = ME->getBase()->getType();
    if (ME->isArrow()) {
      const auto *PT = BaseType->getAs<PointerType>();
      if (!PT)
        return QualType();
      BaseType = PT->getPointeeType();
    }
    return BaseType;
  }

  if (const auto *ASE = dyn_cast<ArraySubscriptExpr>(E))
    return getScalarStorageOrderObjectType(Ctx, ASE->getBase());

  return QualType();
}

/// A scalar array whose elements occupy one target byte has no byte order to
/// reverse. Keep the array check here, rather than changing the shared type
/// classifier, so CodeGen continues to use the existing SSO type categories.
inline bool hasSingleByteScalarArrayElements(const ASTContext &Ctx,
                                            QualType Ty) {
  bool IsArray = false;
  while (const auto *AT = Ctx.getAsArrayType(Ty)) {
    IsArray = true;
    Ty = AT->getElementType();
  }

  if (!IsArray)
    return false;

  if (const auto *AT = Ty->getAs<AtomicType>())
    Ty = AT->getValueType();

  return isScalarStorageOrderScalarType(Ty) &&
         Ctx.getTypeSizeInChars(Ty).getQuantity() == 1;
}

/// Classify storage denoted by an expression reached through a field of a
/// reverse-order aggregate. Array subscripts retain the association with the
/// originating field while their current result type identifies a subarray or
/// scalar leaf.
inline ScalarStorageOrderTypeClass
classifyAddressOperand(const ASTContext &Ctx, const Expr *E) {
  const FieldDecl *FD = getScalarStorageOrderField(E);
  QualType ObjectType = getScalarStorageOrderObjectType(Ctx, E);
  if (ObjectType.isNull() || !hasReverseScalarStorageOrder(Ctx, ObjectType))
    return ScalarStorageOrderTypeClass::Unaffected;
  if (FD && hasSingleByteScalarArrayElements(Ctx, FD->getType()))
    return ScalarStorageOrderTypeClass::Unaffected;
  return classifyScalarStorageOrderType(E->IgnoreParenImpCasts()->getType());
}

/// Array-to-pointer conversion is an implementation detail of subscripting and
/// must not produce -Wscalar-storage-order. It is an observable address request
/// everywhere else. Check both sides of the expression so this covers a[i],
/// (a)[i], i[a], and i[(a)] without depending on AST parent links that do not
/// exist yet when the conversion is formed.
inline bool isArraySubscriptOperand(const ASTContext &Ctx, const Expr *E) {
  const SourceManager &SM = Ctx.getSourceManager();
  const LangOptions &LangOpts = Ctx.getLangOpts();

  auto IsAdjacentToSquareBracket = [&](SourceLocation Begin,
                                       SourceLocation End) {
    if (Begin.isInvalid() || End.isInvalid())
      return false;

    if (std::optional<Token> Next =
            Lexer::findNextToken(End, SM, LangOpts))
      if (Next->is(tok::l_square))
        return true;

    if (std::optional<Token> Previous =
            Lexer::findPreviousToken(Begin, SM, LangOpts,
                                     /*IncludeComments=*/false))
      if (Previous->is(tok::l_square))
        return true;

    return false;
  };

  SourceRange Range = E->getSourceRange();
  if (IsAdjacentToSquareBracket(Range.getBegin(), Range.getEnd()))
    return true;

  // Raw token lookup intentionally declines locations inside macros. The
  // spelling locations still let us recognize the common case where the
  // subscript syntax itself is written in a macro body.
  if (Range.getBegin().isMacroID() || Range.getEnd().isMacroID())
    return IsAdjacentToSquareBracket(SM.getSpellingLoc(Range.getBegin()),
                                     SM.getSpellingLoc(Range.getEnd()));

  return false;
}

inline void diagnoseArrayDecay(const Expr *E) {
  if (!E || !E->getType()->isArrayType())
    return;

  const FieldDecl *FD = getScalarStorageOrderField(E);
  if (!FD)
    return;

  const ASTContext &Ctx = FD->getASTContext();
  if (classifyAddressOperand(Ctx, E) !=
          ScalarStorageOrderTypeClass::ScalarArray ||
      isArraySubscriptOperand(Ctx, E))
    return;

  Ctx.getDiagnostics()
      .Report(E->getExprLoc(),
              diag::warn_typecheck_address_of_scalar_storage_order_array)
      << E->getSourceRange();
}

/// Exact-match overload selected by expression calls from CheckAddressOfOperand.
/// The legacy helper in SemaExpr is retained under the same overload set with a
/// function-pointer marker, allowing this repair to remain narrowly scoped.
inline bool scalarStorageOrderAddressCheck(const ASTContext &Ctx, const Expr *E,
                                           std::nullptr_t) {
  return classifyAddressOperand(Ctx, E) ==
         ScalarStorageOrderTypeClass::Scalar;
}

inline void diagnoseArrayAddress(Sema &S, SourceLocation OpLoc, const Expr *E) {
  if (classifyAddressOperand(S.Context, E) !=
      ScalarStorageOrderTypeClass::ScalarArray)
    return;
  S.Diag(OpLoc,
         diag::warn_typecheck_address_of_scalar_storage_order_array)
      << E->getSourceRange();
}

struct PointerConversionState {
  const Sema *SemaInstance = nullptr;
  SourceLocation Loc;
  bool IsNullPointer = false;
};

inline PointerConversionState &pointerConversionState() {
  static LLVM_THREAD_LOCAL PointerConversionState State;
  return State;
}

/// CheckSingleAssignmentConstraints sends null pointer constants through a
/// special pointer-conversion path before consulting pointer compatibility.
/// Record that fact so an explicit (void *)0 remains compatible with either
/// scalar storage order, matching GCC and the C null-pointer rules.
inline void notePointerConversion(Sema &S, const Expr *E) {
  PointerConversionState &State = pointerConversionState();
  State = PointerConversionState();
  if (!E)
    return;

  State.SemaInstance = &S;
  State.Loc = E->getExprLoc();
  State.IsNullPointer = E->isNullPointerConstant(
      S.Context, Expr::NPC_ValueDependentIsNull);
}

inline bool consumeMatchingNullPointerConversion(Sema &S,
                                                 SourceLocation Loc) {
  PointerConversionState &State = pointerConversionState();
  const bool Matches = State.SemaInstance == &S && State.Loc == Loc;
  const bool IsNullPointer = Matches && State.IsNullPointer;
  if (State.SemaInstance == &S)
    State = PointerConversionState();
  return IsNullPointer;
}

inline bool pointerTargetsReverseAggregate(const ASTContext &Ctx,
                                           QualType PointerTy) {
  const auto *Pointer = PointerTy->getAs<clang::PointerType>();
  if (!Pointer)
    return false;
  QualType Pointee = Pointer->getPointeeType();
  return getScalarStorageOrderRecord(Ctx, Pointee) &&
         hasReverseScalarStorageOrder(Ctx, Pointee);
}

inline std::optional<Token> getRawTokenAt(const ASTContext &Ctx,
                                          SourceLocation Loc) {
  if (Loc.isInvalid())
    return std::nullopt;

  const SourceManager &SM = Ctx.getSourceManager();
  Loc = SM.getExpansionLoc(Loc);
  Token Tok;
  if (Loc.isInvalid() ||
      Lexer::getRawToken(Loc, Tok, SM, Ctx.getLangOpts(),
                         /*IgnoreWhiteSpace=*/true))
    return std::nullopt;
  return Tok;
}

inline const IdentifierInfo *getDirectCallIdentifier(const ASTContext &Ctx,
                                                      SourceLocation Loc) {
  std::optional<Token> Tok = getRawTokenAt(Ctx, Loc);
  if (!Tok || !Tok->is(tok::identifier))
    return nullptr;

  const SourceManager &SM = Ctx.getSourceManager();
  std::optional<Token> Next =
      Lexer::findNextToken(Tok->getLocation(), SM, Ctx.getLangOpts());
  return Next && Next->is(tok::l_paren) ? Tok->getIdentifierInfo() : nullptr;
}

/// Find the direct call whose argument begins at Loc. This deliberately uses
/// tokens because the CallExpr parent does not exist yet while argument
/// conversions are being formed.
inline const IdentifierInfo *
getEnclosingCallIdentifier(const ASTContext &Ctx, SourceLocation Loc) {
  if (Loc.isInvalid())
    return nullptr;

  const SourceManager &SM = Ctx.getSourceManager();
  const LangOptions &LangOpts = Ctx.getLangOpts();
  SourceLocation Cursor = SM.getExpansionLoc(Loc);
  unsigned ParenDepth = 0;
  unsigned BracketDepth = 0;
  unsigned BraceDepth = 0;

  for (unsigned Count = 0; Count != 128 && Cursor.isValid(); ++Count) {
    std::optional<Token> Previous =
        Lexer::findPreviousToken(Cursor, SM, LangOpts,
                                 /*IncludeComments=*/false);
    if (!Previous)
      return nullptr;
    Cursor = Previous->getLocation();

    if (Previous->is(tok::r_paren)) {
      ++ParenDepth;
      continue;
    }
    if (Previous->is(tok::l_paren)) {
      if (ParenDepth) {
        --ParenDepth;
        continue;
      }
      if (BracketDepth || BraceDepth)
        continue;

      std::optional<Token> Callee =
          Lexer::findPreviousToken(Previous->getLocation(), SM, LangOpts,
                                   /*IncludeComments=*/false);
      if (Callee && Callee->is(tok::identifier))
        return Callee->getIdentifierInfo();
      continue;
    }
    if (Previous->is(tok::r_square)) {
      ++BracketDepth;
      continue;
    }
    if (Previous->is(tok::l_square)) {
      if (BracketDepth)
        --BracketDepth;
      continue;
    }
    if (Previous->is(tok::r_brace)) {
      ++BraceDepth;
      continue;
    }
    if (Previous->is(tok::l_brace)) {
      if (BraceDepth)
        --BraceDepth;
      else if (!ParenDepth && !BracketDepth)
        return nullptr;
      continue;
    }
    if (Previous->is(tok::semi) && !ParenDepth && !BracketDepth &&
        !BraceDepth)
      return nullptr;
  }

  return nullptr;
}

inline const FunctionDecl *lookupDirectFunction(Sema &S,
                                                const IdentifierInfo *II,
                                                SourceLocation Loc) {
  if (!II || !S.TUScope)
    return nullptr;
  NamedDecl *D = S.LookupSingleName(S.TUScope,
                                    const_cast<IdentifierInfo *>(II), Loc,
                                    Sema::LookupOrdinaryName);
  if (const auto *FD = dyn_cast_or_null<FunctionDecl>(D))
    return FD;
  if (const auto *FTD = dyn_cast_or_null<FunctionTemplateDecl>(D))
    return FTD->getTemplatedDecl();
  return nullptr;
}

inline bool isBuiltinFunction(Sema &S, const IdentifierInfo *II,
                              SourceLocation Loc) {
  if (!II)
    return false;
  const FunctionDecl *FD = lookupDirectFunction(S, II, Loc);
  return FD && FD->getBuiltinID() != 0;
}

inline bool isMallocLikeFunction(Sema &S, const IdentifierInfo *II,
                                 SourceLocation Loc) {
  const FunctionDecl *FD = lookupDirectFunction(S, II, Loc);
  return FD && FD->hasAttr<RestrictAttr>();
}

inline bool isReturnExpression(const ASTContext &Ctx, SourceLocation Loc) {
  if (Loc.isInvalid())
    return false;
  const SourceManager &SM = Ctx.getSourceManager();
  std::optional<Token> Previous = Lexer::findPreviousToken(
      SM.getExpansionLoc(Loc), SM, Ctx.getLangOpts(),
      /*IncludeComments=*/false);
  return (Previous && isScalarStorageOrderReturnToken(*Previous)) ||
         isParenthesizedScalarStorageOrderReturn(Ctx, Loc);
}

inline bool suppressPointerOrderDiagnostic(Sema &S, SourceLocation Loc) {
  if (consumeMatchingNullPointerConversion(S, Loc))
    return true;

  // GCC deliberately permits builtins such as memcpy to move the object
  // representation without diagnosing the argument conversion.
  if (const IdentifierInfo *Callee =
          getEnclosingCallIdentifier(S.Context, Loc))
    return isBuiltinFunction(S, Callee, Loc);

  // Allocation calls marked malloc are exempt for assignment and
  // initialization, but not for returns.
  if (isReturnExpression(S.Context, Loc))
    return false;
  if (const IdentifierInfo *Callee = getDirectCallIdentifier(S.Context, Loc))
    return isBuiltinFunction(S, Callee, Loc) ||
           isMallocLikeFunction(S, Callee, Loc);

  return false;
}

inline void diagnosePointerOrderMismatch(Sema &S, QualType LHSType,
                                         QualType RHSType, SourceLocation Loc,
                                         bool CheckExemptions = true) {
  if (S.getLangOpts().CPlusPlus ||
      (CheckExemptions && suppressPointerOrderDiagnostic(S, Loc)))
    return;

  if (pointerTargetsReverseAggregate(S.Context, LHSType) !=
      pointerTargetsReverseAggregate(S.Context, RHSType))
    S.Diag(Loc, diag::warn_scalar_storage_order_incompatible_pointer)
        << LHSType << RHSType;
}

struct PointerOrderCheckState {
  const Sema *SemaInstance = nullptr;
  SourceLocation Loc;
};

inline PointerOrderCheckState &pointerOrderCheckState() {
  static LLVM_THREAD_LOCAL PointerOrderCheckState State;
  return State;
}

class ScopedPointerOrderCheck {
  PointerOrderCheckState Previous;
  bool Active = false;

public:
  ScopedPointerOrderCheck(Sema &S, SourceLocation Loc, bool ShouldActivate)
      : Previous(pointerOrderCheckState()), Active(ShouldActivate) {
    if (Active)
      pointerOrderCheckState() = {&S, Loc};
  }

  ~ScopedPointerOrderCheck() {
    if (Active)
      pointerOrderCheckState() = Previous;
  }
};

inline bool pointerOrderAlreadyChecked(Sema &S, SourceLocation Loc) {
  const PointerOrderCheckState &State = pointerOrderCheckState();
  return State.SemaInstance == &S && State.Loc == Loc;
}

/// Exact-match overload selected by pointer-assignment calls in SemaExpr. The
/// transformed legacy helper remains responsible for ordinary C compatibility;
/// this layer adds GCC's target-relative scalar-storage-order warning. Calls
/// routed through CheckSingleAssignmentConstraints have already been checked
/// with their original typedef sugar and are not diagnosed twice here.
inline AssignConvertType scalarStorageOrderPointerAssignmentCheck(
    Sema &S, QualType LHSType, QualType RHSType, SourceLocation Loc,
    std::nullptr_t) {
  if (!pointerOrderAlreadyChecked(S, Loc))
    diagnosePointerOrderMismatch(S, LHSType, RHSType, Loc);

  return ::scalarStorageOrderPointerAssignmentCheck(
      S, LHSType, RHSType, Loc,
      static_cast<::ScalarStorageOrderPointerAssignmentMarker>(nullptr));
}

/// Preserve typedef sugar until scalar-storage-order compatibility has been
/// checked. CheckAssignmentConstraints canonicalizes immediately, so performing
/// this step there would make opposite-order views of one record indistinguish-
/// able. This shared path covers assignment, initialization, arguments, and
/// returns through CheckSingleAssignmentConstraints.
inline AssignConvertType scalarStorageOrderAssignmentConstraints(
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
  if (CheckPointers)
    diagnosePointerOrderMismatch(S, LHSType, RHSType, Loc);
  ScopedPointerOrderCheck Checked(S, Loc, CheckPointers);

  return S.CheckAssignmentConstraints(LHSType, RHS, Kind, ConvertRHS);
}

} // namespace clang::scalar_storage_order_detail


#include "ScalarStorageOrderPointerOperators.h"

#endif // LLVM_CLANG_LIB_SEMA_SCALARSTORAGEORDERSEMA_H
