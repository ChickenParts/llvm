//===-- ScalarStorageOrderComplex.h - Complex SSO conversion ----*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Keep the representation conversion for complex scalar-storage-order lvalues
// in one place. A complex value is two arithmetic scalar components: each
// component is byte-swapped independently, while the real/imaginary ordering is
// unchanged.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_CLANG_LIB_CODEGEN_SCALARSTORAGEORDERCOMPLEX_H
#define LLVM_CLANG_LIB_CODEGEN_SCALARSTORAGEORDERCOMPLEX_H

namespace clang::CodeGen::scalar_storage_order_detail {

inline QualType getComplexElementType(LValue LV) {
  QualType Ty = LV.getType();
  if (const auto *AT = Ty->getAs<AtomicType>())
    Ty = AT->getValueType();
  return Ty->castAs<ComplexType>()->getElementType();
}

inline llvm::Value *convertComponent(CodeGenFunction &CGF, LValue LV,
                                     llvm::Value *Value) {
  if (!Value || !LV.isReverseScalarStorageOrder())
    return Value;
  return CGF.emitScalarByteSwap(Value, getComplexElementType(LV));
}

inline CodeGenFunction::ComplexPairTy
convertPair(CodeGenFunction &CGF, LValue LV,
            CodeGenFunction::ComplexPairTy Value) {
  Value.first = convertComponent(CGF, LV, Value.first);
  Value.second = convertComponent(CGF, LV, Value.second);
  return Value;
}

struct ComplexLoadTransform {
  CodeGenFunction &CGF;
  LValue LV;
};

inline ComplexLoadTransform makeLoadTransform(CodeGenFunction &CGF,
                                               LValue LV) {
  return {CGF, LV};
}

inline llvm::Value *operator|(llvm::Value *Value,
                              ComplexLoadTransform Transform) {
  return convertComponent(Transform.CGF, Transform.LV, Value);
}

inline llvm::Value *convertStoreValue(CodeGenFunction &CGF, LValue LV,
                                      llvm::Value *Value) {
  return convertComponent(CGF, LV, Value);
}

struct AtomicLoadTransform {
  CodeGenFunction &CGF;
  LValue LV;

  // This deliberately mirrors the trailing RValue::getComplexVal() call in
  // CGExprComplex. Operator precedence makes that call select this tag, after
  // which operator| converts the pair returned by the atomic load.
  AtomicLoadTransform getComplexVal() const { return *this; }
};

inline AtomicLoadTransform makeAtomicLoadTransform(CodeGenFunction &CGF,
                                                    LValue LV) {
  return {CGF, LV};
}

inline CodeGenFunction::ComplexPairTy operator|(RValue Value,
                                                AtomicLoadTransform Transform) {
  return convertPair(Transform.CGF, Transform.LV, Value.getComplexVal());
}

inline RValue convertStoreRValue(CodeGenFunction &CGF, LValue LV,
                                 RValue Value) {
  if (!LV.isReverseScalarStorageOrder())
    return Value;
  return RValue::getComplex(convertPair(CGF, LV, Value.getComplexVal()));
}

} // namespace clang::CodeGen::scalar_storage_order_detail

#endif // LLVM_CLANG_LIB_CODEGEN_SCALARSTORAGEORDERCOMPLEX_H
