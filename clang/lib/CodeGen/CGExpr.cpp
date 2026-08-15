//===--- CGExpr.cpp - Emit LLVM Code from Expressions ---------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// The preserved implementation is in CGExpr.inc. Include all dependencies
// before narrowly interposing on the casts and lvalue construction used by
// scalar_storage_order. Padded floating-point values use their fixed-width SSA
// representation, while padded _BitInt values retain and correctly extend to
// their complete storage mode.
//
//===----------------------------------------------------------------------===//

#include "ABIInfoImpl.h"
#include "CGCUDARuntime.h"
#include "CGCXXABI.h"
#include "CGCall.h"
#include "CGCleanup.h"
#include "CGDebugInfo.h"
#include "CGHLSLRuntime.h"
#include "CGObjCRuntime.h"
#include "CGOpenMPRuntime.h"
#include "CGRecordLayout.h"
#include "CodeGenFunction.h"
#include "CodeGenModule.h"
#include "CodeGenPGO.h"
#include "ConstantEmitter.h"
#include "TargetInfo.h"
#include "clang/AST/ASTContext.h"
#include "clang/AST/ASTLambda.h"
#include "clang/AST/Attr.h"
#include "clang/AST/DeclObjC.h"
#include "clang/AST/Expr.h"
#include "clang/AST/InferAlloc.h"
#include "clang/AST/NSAPI.h"
#include "clang/AST/ParentMapContext.h"
#include "clang/AST/StmtVisitor.h"
#include "clang/Basic/Builtins.h"
#include "clang/Basic/CodeGenOptions.h"
#include "clang/Basic/Module.h"
#include "clang/Basic/SourceManager.h"
#include "llvm/ADT/STLExtras.h"
#include "llvm/ADT/ScopeExit.h"
#include "llvm/ADT/StringExtras.h"
#include "llvm/IR/Constants.h"
#include "llvm/IR/DataLayout.h"
#include "llvm/IR/Intrinsics.h"
#include "llvm/IR/LLVMContext.h"
#include "llvm/IR/MDBuilder.h"
#include "llvm/IR/MatrixBuilder.h"
#include "llvm/Support/ConvertUTF.h"
#include "llvm/Support/Endian.h"
#include "llvm/Support/MathExtras.h"
#include "llvm/Support/Path.h"
#include "llvm/Support/xxhash.h"
#include "llvm/Transforms/Utils/SanitizerStats.h"

#include <numeric>
#include <optional>
#include <string>

#include "ScalarStorageOrderBitCast.h"
#include "ScalarStorageOrderCodeGen.h"

#define getTypeSize(Type)                                                    \
  getTypeSize(::clang::CodeGen::scalar_storage_order_detail::                \
                  rememberScalarStorageOrderType(Type))

#define SSO_CREATE_BITCAST_2(Value, Type)                                    \
  ([&]() {                                                                   \
    llvm::Value *SSOValue = (Value);                                         \
    llvm::Type *SSOType = (Type);                                            \
    return CreateBitCast(                                                    \
        SSOValue,                                                            \
        ::clang::CodeGen::scalar_storage_order_detail::                      \
            adjustScalarStorageOrderBitCastType(SSOValue, SSOType));         \
  }())
#define SSO_CREATE_BITCAST_3(Value, Type, Name)                              \
  ([&]() {                                                                   \
    llvm::Value *SSOValue = (Value);                                         \
    llvm::Type *SSOType = (Type);                                            \
    const llvm::Twine &SSOName = (Name);                                     \
    return CreateBitCast(                                                    \
        SSOValue,                                                            \
        ::clang::CodeGen::scalar_storage_order_detail::                      \
            adjustScalarStorageOrderBitCastType(SSOValue, SSOType),          \
        SSOName);                                                            \
  }())
#define SSO_SELECT_CREATE_BITCAST(_1, _2, _3, Name, ...) Name
#define CreateBitCast(...)                                                   \
  SSO_SELECT_CREATE_BITCAST(__VA_ARGS__, SSO_CREATE_BITCAST_3,               \
                            SSO_CREATE_BITCAST_2, SSO_CREATE_BITCAST_UNUSED)( \
      __VA_ARGS__)

#define SSO_CREATE_INT_CAST_3(Value, Type, Signed)                           \
  CreateIntCast(Value, Type, Signed)
#define SSO_CREATE_INT_CAST_4(Value, Type, Signed, Name)                     \
  ([&]() {                                                                   \
    llvm::Value *SSOValue = (Value);                                         \
    llvm::Type *SSOType = (Type);                                            \
    const bool SSOSigned = (Signed);                                         \
    const llvm::Twine &SSOName = (Name);                                     \
    return CreateIntCast(                                                    \
        SSOValue,                                                            \
        ::clang::CodeGen::scalar_storage_order_detail::                      \
            adjustScalarStorageOrderIntCastType(SSOValue, SSOType, SSOName), \
        ::clang::CodeGen::scalar_storage_order_detail::                      \
            adjustScalarStorageOrderIntCastSigned(                           \
                SSOValue, SSOType, SSOSigned, SSOName),                      \
        SSOName);                                                            \
  }())
#define SSO_SELECT_CREATE_INT_CAST(_1, _2, _3, _4, Name, ...) Name
#define CreateIntCast(...)                                                   \
  SSO_SELECT_CREATE_INT_CAST(__VA_ARGS__, SSO_CREATE_INT_CAST_4,             \
                             SSO_CREATE_INT_CAST_3,                          \
                             SSO_CREATE_INT_CAST_UNUSED)(__VA_ARGS__)

// EmitLValueForField contains two MakeAddrLValue calls after its unique
// MakeBitfield call: one for a reference field and one for the final field
// lvalue. Prepare two one-shot stages and activate the first from MakeBitfield,
// leaving every other MakeAddrLValue call in CGExpr.inc untouched.
#pragma push_macro("MakeAddrLValue")
#undef MakeAddrLValue
#define MakeAddrLValue(...)                                                  \
  _Pragma("pop_macro(\"MakeAddrLValue\")")                                \
      MakeAddrLValue(__VA_ARGS__) |                                          \
      ::clang::CodeGen::scalar_storage_order_detail::                        \
          scalarStorageOrderLValueTag(*this, base.getType())
#pragma push_macro("MakeAddrLValue")
#undef MakeAddrLValue
#define MakeAddrLValue(...)                                                  \
  _Pragma("pop_macro(\"MakeAddrLValue\")")                                \
      MakeAddrLValue(__VA_ARGS__) |                                          \
      ::clang::CodeGen::scalar_storage_order_detail::                        \
          scalarStorageOrderLValueTag(*this, base.getType())
#pragma push_macro("MakeAddrLValue")
#undef MakeAddrLValue

// The preserved field builder sets reverse storage order twice after its
// unique MakeBitfield call. Stage those two setters exactly like the lvalue
// constructors above. This is intentionally not a translation-unit-wide macro:
// an earlier array-subscript setter has no `base` variable and must retain its
// original propagated value.
#pragma push_macro("setReverseScalarStorageOrder")
#undef setReverseScalarStorageOrder
#define setReverseScalarStorageOrder(Value)                                  \
  _Pragma("pop_macro(\"setReverseScalarStorageOrder\")")                  \
      setReverseScalarStorageOrder(                                          \
          ::clang::CodeGen::scalar_storage_order_detail::                    \
              reverseScalarStorageOrderForObject(*this, base.getType()))
#pragma push_macro("setReverseScalarStorageOrder")
#undef setReverseScalarStorageOrder
#define setReverseScalarStorageOrder(Value)                                  \
  _Pragma("pop_macro(\"setReverseScalarStorageOrder\")")                  \
      setReverseScalarStorageOrder(                                          \
          ::clang::CodeGen::scalar_storage_order_detail::                    \
              reverseScalarStorageOrderForObject(*this, base.getType()))
#pragma push_macro("setReverseScalarStorageOrder")
#undef setReverseScalarStorageOrder

#pragma push_macro("MakeBitfield")
#undef MakeBitfield
#define MakeBitfield(Addr, Info, Type, BaseInfo, TBAAInfo)                   \
  _Pragma("pop_macro(\"MakeAddrLValue\")")                                \
  _Pragma("pop_macro(\"setReverseScalarStorageOrder\")")                 \
  _Pragma("pop_macro(\"MakeBitfield\")")                                 \
      MakeBitfield(                                                          \
          Addr,                                                              \
          ::clang::CodeGen::scalar_storage_order_detail::                    \
              adjustScalarStorageOrderBitFieldInfo(*this, base.getType(),    \
                                                    Info),                    \
          Type, BaseInfo, TBAAInfo) |                                        \
      ::clang::CodeGen::scalar_storage_order_detail::                        \
          scalarStorageOrderLValueTag(*this, base.getType())

#include "CGExpr.inc"

#undef MakeBitfield
#undef setReverseScalarStorageOrder
#undef MakeAddrLValue
#undef CreateIntCast
#undef SSO_SELECT_CREATE_INT_CAST
#undef SSO_CREATE_INT_CAST_4
#undef SSO_CREATE_INT_CAST_3
#undef CreateBitCast
#undef SSO_SELECT_CREATE_BITCAST
#undef SSO_CREATE_BITCAST_3
#undef SSO_CREATE_BITCAST_2
#undef getTypeSize
