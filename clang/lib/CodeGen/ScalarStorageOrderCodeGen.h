//===-- ScalarStorageOrderCodeGen.h - SSO lvalue helpers --------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_CLANG_LIB_CODEGEN_SCALARSTORAGEORDERCODEGEN_H
#define LLVM_CLANG_LIB_CODEGEN_SCALARSTORAGEORDERCODEGEN_H

#include "CGCall.h"
#include "CGRecordLayout.h"
#include "CodeGenFunction.h"
#include "CodeGenModule.h"
#include "TargetInfo.h"
#include "clang/AST/ScalarStorageOrder.h"
#include "llvm/IR/Attributes.h"
#include "llvm/Support/AtomicOrdering.h"
#include <map>
#include <utility>

namespace clang::CodeGen::scalar_storage_order_detail {

inline bool recordLayoutUsesBigEndian(const ASTContext &Context,
                                      const RecordDecl *Record) {
  if (const auto *Attr =
          Record ? Record->getAttr<ScalarStorageOrderAttr>() : nullptr)
    return Attr->getScalarStorageOrder() == ScalarStorageOrderAttr::BigEndian;
  return Context.getTargetInfo().isBigEndian();
}

/// A CGBitFieldInfo is cached by FieldDecl and therefore by RecordDecl. When a
/// typedef gives that record a different effective order, mirror the logical
/// extraction offset while retaining the shared storage size and location.
/// References returned from the thread-local map are stable for the lifetime of
/// the compilation thread, which is required because LValue stores a pointer to
/// the descriptor.
inline const CGBitFieldInfo &
adjustScalarStorageOrderBitFieldInfo(const ASTContext &Context,
                                     QualType ObjectType,
                                     const CGBitFieldInfo &Info) {
  const RecordDecl *Record =
      getScalarStorageOrderRecord(Context, ObjectType);
  if (!Record)
    return Info;

  const bool DesiredBigEndian =
      scalarStorageOrderUsesBigEndian(Context, ObjectType);
  if (DesiredBigEndian == recordLayoutUsesBigEndian(Context, Record))
    return Info;

  using CacheKey = std::pair<const CGBitFieldInfo *, bool>;
  struct CacheState {
    const ASTContext *Context = nullptr;
    std::map<CacheKey, CGBitFieldInfo> Entries;
  };
  static thread_local CacheState Cache;

  // Clang tools can compile many translation units in one process. Bound the
  // stable-node cache to the current ASTContext, and refresh an existing node
  // on every lookup so allocator address reuse cannot expose a stale layout.
  if (Cache.Context != &Context) {
    Cache.Context = &Context;
    Cache.Entries.clear();
  }

  CacheKey Key(&Info, DesiredBigEndian);
  auto [It, Inserted] = Cache.Entries.emplace(Key, Info);
  (void)Inserted;
  CGBitFieldInfo &Adjusted = It->second;
  Adjusted = Info;
  Adjusted.Offset =
      Adjusted.StorageSize - (Adjusted.Offset + Adjusted.Size);
  return Adjusted;
}

inline const CGBitFieldInfo &
adjustScalarStorageOrderBitFieldInfo(CodeGenFunction &CGF,
                                     QualType ObjectType,
                                     const CGBitFieldInfo &Info) {
  return adjustScalarStorageOrderBitFieldInfo(CGF.getContext(), ObjectType,
                                              Info);
}

inline bool reverseScalarStorageOrderForObject(CodeGenFunction &CGF,
                                               QualType ObjectType) {
  return hasReverseScalarStorageOrder(CGF.getContext(), ObjectType);
}

/// Only arithmetic scalar fields and arrays whose ultimate element is an
/// arithmetic scalar participate in scalar_storage_order. The enclosing
/// aggregate's order must never leak into pointer, pointer-array, vector, or
/// nested-record lvalues: doing so would byte-swap native representations (and
/// can corrupt segmented pointers by exchanging their offset and segment).
inline bool reverseScalarStorageOrderForField(CodeGenFunction &CGF,
                                              QualType ObjectType,
                                              QualType FieldType) {
  return isScalarStorageOrderAffectedType(FieldType) &&
         reverseScalarStorageOrderForObject(CGF, ObjectType);
}

/// Used only while the preserved EmitLValueForField implementation is being
/// included. Substituting this type into its two legacy RecordDecl::getAttr
/// checks makes those branches unreachable, so the typedef-aware lvalue tags
/// are not overwritten by the shared RecordDecl's order.
class SuppressedScalarStorageOrderAttr final : public Attr {
public:
  using ScalarStorageOrderType =
      ScalarStorageOrderAttr::ScalarStorageOrderType;
  static constexpr ScalarStorageOrderType BigEndian =
      ScalarStorageOrderAttr::BigEndian;

  SuppressedScalarStorageOrderAttr() = delete;
  static bool classof(const Attr *) { return false; }
  ScalarStorageOrderType getScalarStorageOrder() const { return BigEndian; }
};

/// Forward either MakeAddrLValue overload used by EmitLValueForField and tag
/// the result only when the field's own type participates in the effective
/// order of the immediate aggregate object.
template <typename... Args>
inline LValue makeScalarStorageOrderAddrLValue(CodeGenFunction &CGF,
                                               QualType ObjectType,
                                               QualType FieldType,
                                               Args &&...Values) {
  LValue Value = CGF.MakeAddrLValue(std::forward<Args>(Values)...);
  Value.setReverseScalarStorageOrder(
      reverseScalarStorageOrderForField(CGF, ObjectType, FieldType));
  return Value;
}

struct ScalarStorageOrderLValueTag {
  bool Reverse = false;
};

inline ScalarStorageOrderLValueTag
scalarStorageOrderLValueTag(CodeGenFunction &CGF, QualType ObjectType,
                            QualType FieldType) {
  return {reverseScalarStorageOrderForField(CGF, ObjectType, FieldType)};
}

inline LValue operator|(LValue Value, ScalarStorageOrderLValueTag Tag) {
  Value.setReverseScalarStorageOrder(Tag.Reverse);
  return Value;
}

/// Emit the generic libatomic ABI used by Clang's ordinary atomic lowering.
/// Padded floating scalar-storage-order fields are loaded and stored through
/// their complete integer object representation, which can be an unsupported
/// width such as i96 on i386. Such widths must use the runtime rather than
/// producing invalid or unlowerable LLVM atomic instructions.
inline void emitScalarStorageOrderAtomicLibcall(CodeGenFunction &CGF,
                                                llvm::StringRef Name,
                                                Address Object,
                                                Address ValueBuffer,
                                                uint64_t SizeInBits) {
  CallArgList Args;
  CharUnits Size = CGF.getContext().toCharUnitsFromBits(SizeInBits);
  Args.add(RValue::get(CGF.CGM.getSize(Size)),
           CGF.getContext().getSizeType());
  Args.add(RValue::get(Object.emitRawPointer(CGF)),
           CGF.getContext().VoidPtrTy);
  Args.add(RValue::get(ValueBuffer.emitRawPointer(CGF)),
           CGF.getContext().VoidPtrTy);
  Args.add(RValue::get(llvm::ConstantInt::get(
               CGF.IntTy,
               static_cast<int>(llvm::toCABI(
                   llvm::AtomicOrdering::SequentiallyConsistent)))),
           CGF.getContext().IntTy);

  const CGFunctionInfo &FnInfo =
      CGF.CGM.getTypes().arrangeBuiltinFunctionCall(
          CGF.getContext().VoidTy, Args);
  llvm::FunctionType *FnTy = CGF.CGM.getTypes().GetFunctionType(FnInfo);
  llvm::AttrBuilder FnAttrs(CGF.getLLVMContext());
  FnAttrs.addAttribute(llvm::Attribute::NoUnwind);
  FnAttrs.addAttribute(llvm::Attribute::WillReturn);
  llvm::AttributeList Attrs = llvm::AttributeList::get(
      CGF.getLLVMContext(), llvm::AttributeList::FunctionIndex, FnAttrs);
  llvm::FunctionCallee Fn =
      CGF.CGM.CreateRuntimeFunction(FnTy, Name, Attrs);
  CGCallee Callee = CGCallee::forDirect(Fn);
  (void)CGF.EmitCall(FnInfo, Callee, ReturnValueSlot(), Args);
}

inline bool paddedAtomicRequiresLibcall(CodeGenFunction &CGF,
                                        Address StorageAddress) {
  const auto *StorageType =
      llvm::dyn_cast<llvm::IntegerType>(StorageAddress.getElementType());
  if (!StorageType)
    return false;
  const uint64_t SizeInBits = StorageType->getBitWidth();
  return !CGF.getContext().getTargetInfo().hasBuiltinAtomic(
      SizeInBits, CGF.getContext().toBits(StorageAddress.getAlignment()));
}

/// Replace the just-created direct atomic load with the target-independent
/// libatomic sequence when the complete padded object width is not natively
/// supported. The caller continues using Load, so update the reference to the
/// ordinary temporary load that contains the runtime result.
inline void repairPaddedAtomicLoad(CodeGenFunction &CGF,
                                   llvm::LoadInst *&Load,
                                   Address StorageAddress) {
  if (!Load || !paddedAtomicRequiresLibcall(CGF, StorageAddress))
    return;

  const auto *StorageType =
      llvm::cast<llvm::IntegerType>(StorageAddress.getElementType());
  Address Temp = CGF.CreateTempAlloca(StorageType,
                                      StorageAddress.getAlignment(),
                                      "sso.atomic.load.tmp");
  emitScalarStorageOrderAtomicLibcall(
      CGF, "__atomic_load", StorageAddress, Temp,
      StorageType->getBitWidth());

  llvm::LoadInst *Replacement =
      CGF.Builder.CreateLoad(Temp, /*Volatile=*/false,
                             "sso.padded.load.libcall");
  Load->replaceAllUsesWith(Replacement);
  Load->eraseFromParent();
  Load = Replacement;
}

/// Replace the just-created direct atomic store with the matching libatomic
/// sequence. Store is redirected to a private temporary so later source-atom
/// and metadata bookkeeping remains attached to a real instruction, while the
/// runtime call performs the observable atomic access to the destination.
inline void repairPaddedAtomicStore(CodeGenFunction &CGF,
                                    llvm::StoreInst *&Store,
                                    llvm::Value *Bits,
                                    Address StorageAddress) {
  if (!Store || !Bits ||
      !paddedAtomicRequiresLibcall(CGF, StorageAddress))
    return;

  const auto *StorageType =
      llvm::cast<llvm::IntegerType>(StorageAddress.getElementType());
  Address Temp = CGF.CreateTempAlloca(StorageType,
                                      StorageAddress.getAlignment(),
                                      "sso.atomic.store.tmp");
  llvm::StoreInst *Replacement =
      CGF.Builder.CreateStore(Bits, Temp, /*Volatile=*/false);
  Store->eraseFromParent();
  Store = Replacement;

  emitScalarStorageOrderAtomicLibcall(
      CGF, "__atomic_store", StorageAddress, Temp,
      StorageType->getBitWidth());
}

} // namespace clang::CodeGen::scalar_storage_order_detail

// ScalarStorageOrderCodeGen.h is included by CGExpr.cpp immediately before the
// two padded-object helpers. Interpose on exactly their Load->setAtomic and
// Store->setAtomic calls. Each replacement begins with the original member name
// so a qualified `Load->setAtomic(...)` expression remains syntactically valid;
// the trailing pragma advances to the next one-shot stage during preprocessing.
#pragma push_macro("setAtomic")
#undef setAtomic
#define setAtomic(Order)                                                     \
  setAtomic(Order) _Pragma("pop_macro(\"setAtomic\")"),                  \
      ::clang::CodeGen::scalar_storage_order_detail::                        \
          repairPaddedAtomicStore(CGF, Store, Bits, StorageAddress)
#pragma push_macro("setAtomic")
#undef setAtomic
#define setAtomic(Order)                                                     \
  setAtomic(Order) _Pragma("pop_macro(\"setAtomic\")"),                  \
      ::clang::CodeGen::scalar_storage_order_detail::                        \
          repairPaddedAtomicLoad(CGF, Load, StorageAddress)

#endif // LLVM_CLANG_LIB_CODEGEN_SCALARSTORAGEORDERCODEGEN_H
