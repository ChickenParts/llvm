//===--- CGExprConstant.cpp - Emit LLVM Code from Constant Expressions ----===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// The preserved implementation is in CGExprConstant.inc. Include all of its
// dependencies first, then install two narrowly scoped interception aliases:
// one records the FieldDecl being appended, and the other converts its complete
// constant memory representation before the old scalar-only conversion runs.
//
//===----------------------------------------------------------------------===//

#include "ABIInfoImpl.h"
#include "CGCXXABI.h"
#include "CGObjCRuntime.h"
#include "CGRecordLayout.h"
#include "CodeGenFunction.h"
#include "CodeGenModule.h"
#include "ConstantEmitter.h"
#include "TargetInfo.h"
#include "clang/AST/APValue.h"
#include "clang/AST/ASTContext.h"
#include "clang/AST/Attr.h"
#include "clang/AST/RecordLayout.h"
#include "clang/AST/StmtVisitor.h"
#include "clang/Basic/Builtins.h"
#include "llvm/ADT/STLExtras.h"
#include "llvm/ADT/Sequence.h"
#include "llvm/Analysis/ConstantFolding.h"
#include "llvm/IR/Constants.h"
#include "llvm/IR/DataLayout.h"
#include "llvm/IR/Function.h"
#include "llvm/IR/GlobalVariable.h"
#include "llvm/Support/SipHash.h"
#include <optional>

#include "ScalarStorageOrderConstant.h"

using ::clang::CodeGen::scalar_storage_order_detail::scalarStorageOrderDynCast;

// Every getParent() occurrence in the preserved implementation denotes a
// FieldDecl named Field. rememberField returns the same parent while arming
// conversion only for non-bitfield fields of reverse-order records.
#define getParent()                                                          \
  getParent()                                                                \
      ? ::clang::CodeGen::scalar_storage_order_detail::rememberField(Field,   \
                                                                      CGM)    \
      : nullptr
#define dyn_cast scalarStorageOrderDynCast

#include "CGExprConstant.inc"

#undef dyn_cast
#undef getParent
