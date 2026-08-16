#!/usr/bin/env python3
"""Apply source fixes already validated by an assertions-enabled local build.

The transformation is intentionally narrow and fails if any expected source
anchor has moved. The script deletes itself and its one-shot workflow so only
normal source changes remain in history after the bot commit.
"""

from __future__ import annotations

from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
WORKFLOW = ROOT / ".github/workflows/sso-apply-validated-fixes.yml"


def read(path: str) -> str:
    return (ROOT / path).read_text(encoding="utf-8")


def write(path: str, text: str) -> None:
    (ROOT / path).write_text(text, encoding="utf-8")


def replace_once(path: str, old: str, new: str) -> None:
    text = read(path)
    count = text.count(old)
    if count != 1:
        raise RuntimeError(f"{path}: expected one match, found {count}")
    write(path, text.replace(old, new, 1))


# Public AST helpers call TargetInfo methods and therefore require its complete
# definition in every inclusion context, not merely CodeGen's local includes.
replace_once(
    "clang/include/clang/AST/ScalarStorageOrder.h",
    '#include "clang/AST/Type.h"\n',
    '#include "clang/AST/Type.h"\n#include "clang/Basic/TargetInfo.h"\n',
)

# RawAddress exposes getPointer(); only the signed Address wrapper needs
# emitRawPointer(CodeGenFunction &).
replace_once(
    "clang/lib/CodeGen/ScalarStorageOrderAtomic.h",
    "Temp.emitRawPointer(CGF)",
    "Temp.getPointer()",
)
replace_once(
    "clang/lib/CodeGen/ScalarStorageOrderAtomic.h",
    "Temp.emitRawPointer(CGF)",
    "Temp.getPointer()",
)

# This LLVM revision keeps the failure-order helper on AtomicCmpXchgInst.
replace_once(
    "clang/lib/CodeGen/CGAtomic.cpp",
    "llvm::getStrongestFailureOrdering(Order)",
    "llvm::AtomicCmpXchgInst::getStrongestFailureOrdering(Order)",
)

# The preserved address load already carries its own SourceLocation argument.
# Name all seven parameters so the wrapper does not prepend a second location.
replace_once(
    "clang/lib/CodeGen/CGExpr.cpp",
    '''#define SSO_LOAD_ADDRESS_CALL(...)                                           \\
  ::clang::CodeGen::scalar_storage_order_detail::emitScalarStorageOrderLoad( \\
      *this, lvalue, Loc, __VA_ARGS__)''',
    '''#define SSO_LOAD_ADDRESS_CALL(Addr, Volatile, Ty, OriginalLoc, BaseInfo,     \\
                              TBAAInfo, IsNontemporal)                        \\
  ::clang::CodeGen::scalar_storage_order_detail::emitScalarStorageOrderLoad( \\
      *this, lvalue, OriginalLoc, Addr, Volatile, Ty, BaseInfo, TBAAInfo,     \\
      IsNontemporal)''',
)

# Avoid shadowing the PointerType class name with the QualType parameter.
replace_once(
    "clang/lib/Sema/ScalarStorageOrderSema.inc",
    '''inline bool pointerTargetsReverseAggregate(const ASTContext &Ctx,
                                           QualType PointerType) {
  const auto *Pointer = PointerType->getAs<PointerType>();''',
    '''inline bool pointerTargetsReverseAggregate(const ASTContext &Ctx,
                                           QualType PointerTy) {
  const auto *Pointer = PointerTy->getAs<clang::PointerType>();''',
)

# Replace the translation-unit-wide ImpCastExprToType macro. That old macro also
# rewrote qualified calls in static helper functions and produced invalid uses
# of `this`. Build the macro stack in reverse source order so it is active only
# inside DefaultFunctionArrayConversion and CreateBuiltinArraySubscriptExpr.
path = "clang/lib/Sema/SemaExpr.cpp"
text = read(path)
start_marker = (
    "// All array-to-pointer conversions in this implementation use the canonical"
)
end_marker = (
    "// Preserve the existing pointer-compatibility result while adding GCC's"
)
start = text.find(start_marker)
end = text.find(end_marker, start)
if start < 0 or end < 0:
    raise RuntimeError(f"{path}: scoped cast replacement anchors not found")

scoped_casts = r'''// DefaultFunctionArrayConversion is the semantic choke point for observable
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

'''
text = text[:start] + scoped_casts + text[end:]
for obsolete in (
    "#undef SSO_SELECT_IMPCAST\n",
    "#undef SSO_IMPCAST_6\n",
    "#undef SSO_IMPCAST_5\n",
    "#undef SSO_IMPCAST_4\n",
    "#undef SSO_IMPCAST_3\n",
    "#undef SSO_DIAGNOSE_ARRAY_DECAY\n",
):
    text = text.replace(obsolete, "")
cleanup = "#undef ImpCastExprToType\n"
cleanup_index = text.rfind(cleanup)
if cleanup_index < 0:
    raise RuntimeError(f"{path}: final ImpCastExprToType cleanup not found")
cleanup_end = cleanup_index + len(cleanup)
text = (
    text[:cleanup_end]
    + "#undef SSO_DIAGNOSE_DEFAULT_ARRAY_DECAY\n"
    + text[cleanup_end:]
)
write(path, text)

# Leave no codemod or one-shot workflow in the resulting source commit.
Path(__file__).unlink()
WORKFLOW.unlink()
