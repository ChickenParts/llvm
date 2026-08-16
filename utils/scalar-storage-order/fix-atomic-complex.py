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

atomic = read("clang/lib/CodeGen/CGAtomic.cpp")
atomic = replace_once(
    atomic,
'''  Reverse = LValue.isSimple() && LValue.isReverseScalarStorageOrder() &&
            CGF.getEvaluationKind(ValueType) == TEK_Scalar;
''',
'''  // Both scalar and complex reverse-order objects can be decoded through an
  // LValue and re-encoded into their complete raw object representation.
  Reverse = LValue.isSimple() && LValue.isReverseScalarStorageOrder() &&
            CGF.getEvaluationKind(ValueType) != TEK_Aggregate;
''',
    "CGAtomic reverse-order eligibility",
)
write("clang/lib/CodeGen/CGAtomic.cpp", atomic)

complex_source = read("clang/lib/CodeGen/CGExprComplex.inc")
needle = '''  QualType PromotionTypeLHS =
      getPromotionType(E->getStoredFPFeaturesOrDefault(),
                       E->getComputationLHSType(), IsComplexDivisor);
  if (LHSTy->isAnyComplexType()) {
'''
replacement = '''  QualType PromotionTypeLHS =
      getPromotionType(E->getStoredFPFeaturesOrDefault(),
                       E->getComputationLHSType(), IsComplexDivisor);

  // Native Clang lowers atomic complex compound assignment as a load followed
  // by a store. For a reverse-order object that is doubly wrong: it is not an
  // atomic read-modify-write, and another writer can race between decoding and
  // re-encoding the external representation. Route this case through the raw
  // compare-exchange loop in CodeGenFunction::EmitAtomicUpdate.
  if (E->getLHS()->getType()->isAtomicType() &&
      LHS.isReverseScalarStorageOrder() && LHSTy->isAnyComplexType()) {
    ComplexPairTy Stored;
    CGF.EmitAtomicUpdate(
        LHS, llvm::AtomicOrdering::SequentiallyConsistent,
        [&](RValue OldValue) -> RValue {
          ComplexPairTy Old = OldValue.getComplexVal();
          if (!PromotionTypeLHS.isNull())
            OpInfo.LHS =
                EmitComplexToComplexCast(Old, LHSTy, PromotionTypeLHS, Loc);
          else
            OpInfo.LHS = EmitComplexToComplexCast(Old, LHSTy, OpInfo.Ty, Loc);

          ComplexPairTy Result = (this->*Func)(OpInfo);
          Stored = EmitComplexToComplexCast(Result, OpInfo.Ty, LHSTy, Loc);
          return RValue::getComplex(Stored);
        },
        LHS.isVolatileQualified());
    Val = RValue::getComplex(Stored);
    return LHS;
  }

  if (LHSTy->isAnyComplexType()) {
'''
complex_source = replace_once(
    complex_source, needle, replacement, "CGExprComplex atomic compound update"
)
write("clang/lib/CodeGen/CGExprComplex.inc", complex_source)

test = r'''// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=c11 -O0 -emit-llvm -o - %s | FileCheck %s

struct __attribute__((scalar_storage_order("big-endian"))) AtomicComplex {
  _Atomic(unsigned int _Complex) value;
};

unsigned int _Complex add_atomic_complex(
    struct AtomicComplex *object, unsigned int _Complex rhs) {
  return object->value += rhs;
}

// A reverse-order atomic complex update is one raw CAS loop. The real and
// imaginary words are decoded and encoded independently; they are not swapped
// as one 64-bit scalar, and there is no racy __atomic_store fallback.
// CHECK-LABEL: define{{.*}} @add_atomic_complex(
// CHECK: load atomic i64
// CHECK: call i32 @llvm.bswap.i32
// CHECK: call i32 @llvm.bswap.i32
// CHECK: add i32
// CHECK: add i32
// CHECK: call i32 @llvm.bswap.i32
// CHECK: call i32 @llvm.bswap.i32
// CHECK: cmpxchg ptr
// CHECK-NOT: __atomic_store
'''
write("clang/test/CodeGen/scalar-storage-order-atomic-complex-update.c", test)
