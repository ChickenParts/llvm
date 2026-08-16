//===--- CGExprComplex.cpp - Emit LLVM Code for Complex Exprs -------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// The main implementation remains in CGExprComplex.inc. The narrowly scoped
// aliases below route its complex-memory operations through the shared
// scalar-storage-order conversion helpers and route reverse-order atomic complex
// compound assignments through CodeGenFunction::EmitAtomicUpdate.
//
//===----------------------------------------------------------------------===//

#include "CGDebugInfo.h"
#include "CGOpenMPRuntime.h"
#include "CodeGenFunction.h"
#include "CodeGenModule.h"
#include "ConstantEmitter.h"
#include "ScalarStorageOrderComplex.h"
#include "clang/AST/StmtVisitor.h"
#include "llvm/IR/Constants.h"
#include "llvm/IR/Instructions.h"
#include "llvm/IR/MDBuilder.h"
#include "llvm/IR/Metadata.h"

#define CreateLoad(...)                                                       \
  CreateLoad(__VA_ARGS__) |                                                   \
      ::clang::CodeGen::scalar_storage_order_detail::makeLoadTransform(       \
          CGF, lvalue)
#define CreateStore(Value, Addr, IsVolatile)                                  \
  CreateStore(                                                                \
      ::clang::CodeGen::scalar_storage_order_detail::convertStoreValue(       \
          CGF, lvalue, (Value)),                                              \
      (Addr), (IsVolatile))
#define EmitAtomicLoad(LV, Loc)                                               \
  EmitAtomicLoad((LV), (Loc)) |                                              \
      ::clang::CodeGen::scalar_storage_order_detail::makeAtomicLoadTransform( \
          CGF, (LV))
#define EmitAtomicStore(Value, LV, IsInit)                                    \
  EmitAtomicStore(                                                            \
      ::clang::CodeGen::scalar_storage_order_detail::convertStoreRValue(      \
          CGF, (LV), (Value)),                                                \
      (LV), (IsInit))

// EmitCompoundAssignLValue computes PromotionTypeLHS immediately before its
// first LHSTy->isAnyComplexType() branch. Keep the method name untouched for all
// earlier occurrences, then expose a one-shot replacement at that declaration.
// The replacement emits the reverse-order atomic complex case and reconstructs
// the original branch for every other complex lvalue.
#pragma push_macro("isAnyComplexType")
#undef isAnyComplexType
#define isAnyComplexType()                                                    \
  _Pragma("pop_macro(\"isAnyComplexType\")")                             \
  isAnyComplexType()) {                                                       \
    if (E->getLHS()->getType()->isAtomicType() &&                            \
        LHS.isReverseScalarStorageOrder()) {                                  \
      ComplexPairTy Stored;                                                   \
      CGF.EmitAtomicUpdate(                                                   \
          LHS, llvm::AtomicOrdering::SequentiallyConsistent,                  \
          [&](RValue OldValue) -> RValue {                                    \
            ComplexPairTy Old = OldValue.getComplexVal();                     \
            if (!PromotionTypeLHS.isNull())                                   \
              OpInfo.LHS = EmitComplexToComplexCast(                          \
                  Old, LHSTy, PromotionTypeLHS, Loc);                         \
            else                                                              \
              OpInfo.LHS =                                                    \
                  EmitComplexToComplexCast(Old, LHSTy, OpInfo.Ty, Loc);       \
                                                                            \
            ComplexPairTy Result = (this->*Func)(OpInfo);                    \
            Stored =                                                         \
                EmitComplexToComplexCast(Result, OpInfo.Ty, LHSTy, Loc);      \
            return RValue::getComplex(Stored);                                \
          },                                                                  \
          LHS.isVolatileQualified());                                         \
      Val = RValue::getComplex(Stored);                                       \
      return LHS;                                                             \
    }                                                                         \
  }                                                                           \
  if (LHSTy->isAnyComplexType()
#pragma push_macro("isAnyComplexType")
#undef isAnyComplexType

#pragma push_macro("PromotionTypeLHS")
#undef PromotionTypeLHS
#define PromotionTypeLHS                                                      \
  _Pragma("pop_macro(\"isAnyComplexType\")")                             \
  _Pragma("pop_macro(\"PromotionTypeLHS\")") PromotionTypeLHS

#include "CGExprComplex.inc"

#undef PromotionTypeLHS
#undef isAnyComplexType
#undef EmitAtomicStore
#undef EmitAtomicLoad
#undef CreateStore
#undef CreateLoad
