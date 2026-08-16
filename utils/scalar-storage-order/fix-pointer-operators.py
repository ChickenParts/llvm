#!/usr/bin/env python3
from pathlib import Path

ROOT = Path.cwd()

def read(path: str) -> str:
    return (ROOT / path).read_text()

def write(path: str, text: str) -> None:
    text = "\n".join(line.rstrip() for line in text.splitlines()) + "\n"
    (ROOT / path).write_text(text)

def replace_once(text: str, old: str, new: str, name: str) -> str:
    count = text.count(old)
    if count != 1:
        raise RuntimeError(f"{name}: expected one match, found {count}")
    return text.replace(old, new, 1)

header = read("clang/lib/Sema/ScalarStorageOrderSema.h")
marker = "\n} // namespace clang::scalar_storage_order_detail\n"
helper = r'''
/// Return true when two pointers designate different storage-order views of
/// the same record. Keep this separate from ordinary type compatibility:
/// canonicalization intentionally collapses the typedef views.
inline bool haveIncompatibleScalarStorageOrderPointerTargets(
    const ASTContext &Context, QualType LHS, QualType RHS) {
  const auto *LP = LHS->getAs<PointerType>();
  const auto *RP = RHS->getAs<PointerType>();
  if (!LP || !RP)
    return false;
  return haveIncompatibleScalarStorageOrder(
      Context, LP->getPointeeType(), RP->getPointeeType());
}
'''
header = replace_once(header, marker, helper + marker, "Sema helper insertion")
write("clang/lib/Sema/ScalarStorageOrderSema.h", header)

sema = read("clang/lib/Sema/SemaExpr.inc")
sema = replace_once(
    sema,
'''  diagnoseLogicalNotOnLHSofCheck(*this, LHS, RHS, Loc, Opc);
  diagnoseTautologicalComparison(*this, Loc, LHS.get(), RHS.get(), Opc);

  QualType LHSType = LHS.get()->getType();
  QualType RHSType = RHS.get()->getType();
  if ((LHSType->isArithmeticType() || LHSType->isEnumeralType()) &&
''',
'''  diagnoseLogicalNotOnLHSofCheck(*this, LHS, RHS, Loc, Opc);
  diagnoseTautologicalComparison(*this, Loc, LHS.get(), RHS.get(), Opc);

  QualType LHSType = LHS.get()->getType();
  QualType RHSType = RHS.get()->getType();
  if (!getLangOpts().CPlusPlus &&
      scalar_storage_order_detail::
          haveIncompatibleScalarStorageOrderPointerTargets(
              Context, LHSType, RHSType))
    diagnoseDistinctPointerComparison(*this, Loc, LHS, RHS,
                                      /*IsError=*/false);

  if ((LHSType->isArithmeticType() || LHSType->isEnumeralType()) &&
''',
    "pointer comparison check",
)
sema = replace_once(
    sema,
'''    if (const PointerType *RHSPTy
          = RHS.get()->getType()->getAs<PointerType>()) {
      QualType rpointee = RHSPTy->getPointeeType();

      if (getLangOpts().CPlusPlus) {
''',
'''    if (const PointerType *RHSPTy
          = RHS.get()->getType()->getAs<PointerType>()) {
      QualType rpointee = RHSPTy->getPointeeType();

      if (!getLangOpts().CPlusPlus &&
          scalar_storage_order_detail::
              haveIncompatibleScalarStorageOrderPointerTargets(
                  Context, LHS.get()->getType(), RHS.get()->getType())) {
        diagnosePointerIncompatibility(*this, Loc, LHS.get(), RHS.get());
        return QualType();
      }

      if (getLangOpts().CPlusPlus) {
''',
    "pointer subtraction check",
)
sema = replace_once(
    sema,
'''  // Handle vectors.
  if (LHS.get()->getType()->isVectorType() ||
      RHS.get()->getType()->isVectorType())
    return CheckVectorOperands(LHS, RHS, QuestionLoc, /*isCompAssign*/ false,
                               /*AllowBothBool*/ true,
                               /*AllowBoolConversions*/ false,
                               /*AllowBooleanOperation*/ false,
                               /*ReportInvalid*/ true);

  QualType ResTy = UsualArithmeticConversions(LHS, RHS, QuestionLoc,
''',
'''  // Handle vectors.
  if (LHS.get()->getType()->isVectorType() ||
      RHS.get()->getType()->isVectorType())
    return CheckVectorOperands(LHS, RHS, QuestionLoc, /*isCompAssign*/ false,
                               /*AllowBothBool*/ true,
                               /*AllowBoolConversions*/ false,
                               /*AllowBooleanOperation*/ false,
                               /*ReportInvalid*/ true);

  // Preserve attributed typedef sugar before the usual conversions collapse
  // two views of one record to their common canonical pointer type.
  QualType OriginalLHSTy = LHS.get()->getType();
  QualType OriginalRHSTy = RHS.get()->getType();
  if (scalar_storage_order_detail::
          haveIncompatibleScalarStorageOrderPointerTargets(
              Context, OriginalLHSTy, OriginalRHSTy)) {
    Diag(QuestionLoc, diag::err_typecheck_cond_incompatible_operands)
        << OriginalLHSTy << OriginalRHSTy << LHS.get()->getSourceRange()
        << RHS.get()->getSourceRange();
    return QualType();
  }

  QualType ResTy = UsualArithmeticConversions(LHS, RHS, QuestionLoc,
''',
    "conditional pointer check",
)
write("clang/lib/Sema/SemaExpr.inc", sema)

test = r'''// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=c11 -fsyntax-only -verify %s
// RUN: %clang_cc1 -triple powerpc64-unknown-linux-gnu -std=c11 -fsyntax-only -verify %s

struct Shared {
  int value;
};

typedef struct Shared
    __attribute__((scalar_storage_order("big-endian"))) BigView;
typedef struct Shared
    __attribute__((scalar_storage_order("little-endian"))) LittleView;
typedef struct Shared NativeView;

int compare_views(BigView *big, LittleView *little) {
  int equal = big == little; // expected-warning {{comparison of distinct pointer types}}
  int ordered = big < little; // expected-warning {{comparison of distinct pointer types}}
  return equal + ordered;
}

long subtract_views(BigView *big, LittleView *little) {
  return big - little; // expected-error {{not pointers to compatible types}}
}

void *select_view(int condition, BigView *big, LittleView *little) {
  return condition ? big : little; // expected-error {{incompatible operand types}}
}

int same_view_operations(BigView *a, BigView *b, NativeView *native) {
  long distance = a - b;
  int equal = a == b;
  int null_equal = a == 0;
  int explicit_equal = a == (BigView *)native;
  BigView *selected = equal ? a : b;
  return (int)distance + null_equal + explicit_equal + (selected != 0);
}
'''
write("clang/test/Sema/scalar-storage-order-pointer-operators.c", test)
