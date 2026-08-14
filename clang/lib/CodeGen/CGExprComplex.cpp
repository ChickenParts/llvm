//===--- CGExprComplex.cpp - Emit LLVM Code for Complex Exprs -------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// The main implementation remains in CGExprComplex.inc. The narrowly scoped
// aliases below route its four complex-memory operations through the shared
// scalar-storage-order conversion helpers. All headers are included first so
// the aliases cannot affect declarations in those headers.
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

#include "CGExprComplex.inc"

#undef EmitAtomicStore
#undef EmitAtomicLoad
#undef CreateStore
#undef CreateLoad
