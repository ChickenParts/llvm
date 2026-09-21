//===-- ScalarStorageOrderAtomic.h - raw SSO atomics -----------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Padded floating-point values with reverse scalar storage order must be moved
// atomically as their complete integer object representation.  Reinterpreting
// the reversed bytes as a native floating value before the atomic operation is
// incorrect, while blindly attaching `atomic` to an arbitrary iN load/store is
// invalid on targets that require the generic __atomic_* libcalls.
//
// These helpers mirror CGAtomic's width/alignment decision and generic libcall
// ABI, but leave the loaded value as raw object bits for the caller to unpad and
// byte-swap.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_CLANG_LIB_CODEGEN_SCALARSTORAGEORDERATOMIC_H
#define LLVM_CLANG_LIB_CODEGEN_SCALARSTORAGEORDERATOMIC_H

#include "CGCall.h"
#include "CodeGenFunction.h"
#include "CodeGenModule.h"
#include "TargetInfo.h"
#include "clang/AST/ASTContext.h"
#include "llvm/IR/Attributes.h"
#include "llvm/IR/Constants.h"
#include "llvm/IR/Instructions.h"
#include "llvm/Support/AtomicOrdering.h"

namespace clang::CodeGen::scalar_storage_order_detail {

inline RValue emitScalarStorageOrderAtomicLibcall(CodeGenFunction &CGF,
                                                   llvm::StringRef Name,
                                                   QualType ResultType,
                                                   CallArgList &Args) {
  const CGFunctionInfo &FnInfo =
      CGF.CGM.getTypes().arrangeBuiltinFunctionCall(ResultType, Args);
  llvm::FunctionType *FnTy = CGF.CGM.getTypes().GetFunctionType(FnInfo);
  llvm::AttrBuilder FnAttrs(CGF.getLLVMContext());
  FnAttrs.addAttribute(llvm::Attribute::NoUnwind);
  FnAttrs.addAttribute(llvm::Attribute::WillReturn);
  llvm::AttributeList Attrs = llvm::AttributeList::get(
      CGF.getLLVMContext(), llvm::AttributeList::FunctionIndex, FnAttrs);

  llvm::FunctionCallee Fn = CGF.CGM.CreateRuntimeFunction(FnTy, Name, Attrs);
  return CGF.EmitCall(FnInfo, CGCallee::forDirect(Fn), ReturnValueSlot(), Args);
}

inline bool canInlineScalarStorageOrderAtomic(CodeGenFunction &CGF,
                                               Address Addr,
                                               uint64_t StorageBits) {
  return CGF.getContext().getTargetInfo().hasBuiltinAtomic(
      StorageBits, CGF.getContext().toBits(Addr.getAlignment()));
}

inline llvm::Value *emitScalarStorageOrderAtomicLoadBits(
    CodeGenFunction &CGF, Address StorageAddress, uint64_t StorageBits,
    bool IsVolatile, TBAAAccessInfo TBAAInfo, bool IsNontemporal) {
  if (canInlineScalarStorageOrderAtomic(CGF, StorageAddress, StorageBits)) {
    llvm::LoadInst *Load =
        CGF.Builder.CreateLoad(StorageAddress, IsVolatile,
                               "sso.padded.atomic.load");
    Load->setAtomic(llvm::AtomicOrdering::SequentiallyConsistent);
    CGF.getTargetHooks().setTargetAtomicMetadata(CGF, *Load);
    if (IsNontemporal) {
      llvm::MDNode *Node = llvm::MDNode::get(
          Load->getContext(),
          llvm::ConstantAsMetadata::get(CGF.Builder.getInt32(1)));
      Load->setMetadata(llvm::LLVMContext::MD_nontemporal, Node);
    }
    CGF.CGM.DecorateInstructionWithTBAA(Load, TBAAInfo);
    return Load;
  }

  llvm::Type *StorageType = StorageAddress.getElementType();
  RawAddress Temp = CGF.CreateTempAlloca(StorageType,
                                         StorageAddress.getAlignment(),
                                         "sso.padded.atomic.load.tmp");

  CallArgList Args;
  CharUnits Size = CGF.getContext().toCharUnitsFromBits(StorageBits);
  Args.add(RValue::get(CGF.CGM.getSize(Size)),
           CGF.getContext().getSizeType());
  Args.add(RValue::get(StorageAddress.emitRawPointer(CGF)),
           CGF.getContext().VoidPtrTy);
  Args.add(RValue::get(Temp.getPointer()),
           CGF.getContext().VoidPtrTy);
  Args.add(RValue::get(llvm::ConstantInt::get(
               CGF.IntTy,
               static_cast<int>(llvm::toCABI(
                   llvm::AtomicOrdering::SequentiallyConsistent)))),
           CGF.getContext().IntTy);
  emitScalarStorageOrderAtomicLibcall(CGF, "__atomic_load",
                                      CGF.getContext().VoidTy, Args);
  return CGF.Builder.CreateLoad(Temp, /*IsVolatile=*/false,
                                "sso.padded.atomic.loaded");
}

inline void emitScalarStorageOrderAtomicStoreBits(
    CodeGenFunction &CGF, Address StorageAddress, llvm::Value *Bits,
    uint64_t StorageBits, bool IsVolatile, TBAAAccessInfo TBAAInfo,
    bool IsNontemporal) {
  if (canInlineScalarStorageOrderAtomic(CGF, StorageAddress, StorageBits)) {
    llvm::StoreInst *Store =
        CGF.Builder.CreateStore(Bits, StorageAddress, IsVolatile);
    Store->setAtomic(llvm::AtomicOrdering::SequentiallyConsistent);
    CGF.getTargetHooks().setTargetAtomicMetadata(CGF, *Store);
    CGF.addInstToCurrentSourceAtom(Store, Bits);
    if (IsNontemporal) {
      llvm::MDNode *Node = llvm::MDNode::get(
          Store->getContext(),
          llvm::ConstantAsMetadata::get(CGF.Builder.getInt32(1)));
      Store->setMetadata(llvm::LLVMContext::MD_nontemporal, Node);
    }
    CGF.CGM.DecorateInstructionWithTBAA(Store, TBAAInfo);
    return;
  }

  llvm::Type *StorageType = StorageAddress.getElementType();
  RawAddress Temp = CGF.CreateTempAlloca(StorageType,
                                         StorageAddress.getAlignment(),
                                         "sso.padded.atomic.store.tmp");
  CGF.Builder.CreateStore(Bits, Temp);

  CallArgList Args;
  CharUnits Size = CGF.getContext().toCharUnitsFromBits(StorageBits);
  Args.add(RValue::get(CGF.CGM.getSize(Size)),
           CGF.getContext().getSizeType());
  Args.add(RValue::get(StorageAddress.emitRawPointer(CGF)),
           CGF.getContext().VoidPtrTy);
  Args.add(RValue::get(Temp.getPointer()),
           CGF.getContext().VoidPtrTy);
  Args.add(RValue::get(llvm::ConstantInt::get(
               CGF.IntTy,
               static_cast<int>(llvm::toCABI(
                   llvm::AtomicOrdering::SequentiallyConsistent)))),
           CGF.getContext().IntTy);
  emitScalarStorageOrderAtomicLibcall(CGF, "__atomic_store",
                                      CGF.getContext().VoidTy, Args);
}

} // namespace clang::CodeGen::scalar_storage_order_detail

#endif // LLVM_CLANG_LIB_CODEGEN_SCALARSTORAGEORDERATOMIC_H
