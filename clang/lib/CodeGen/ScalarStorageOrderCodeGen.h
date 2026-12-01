//===-- ScalarStorageOrderCodeGen.h - SSO lvalue helpers --------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_CLANG_LIB_CODEGEN_SCALARSTORAGEORDERCODEGEN_H
#define LLVM_CLANG_LIB_CODEGEN_SCALARSTORAGEORDERCODEGEN_H

#include "CGRecordLayout.h"
#include "CodeGenFunction.h"
#include "clang/AST/ScalarStorageOrder.h"
#include "llvm/Config/llvm-config.h"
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
/// References returned from the map are stable for the lifetime of the
/// compilation thread, which is required because LValue stores a pointer to the
/// descriptor.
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
#if !LLVM_ENABLE_THREADS &&                                                  \
    (defined(LLVM_ON_DOS) || defined(LLVM_ENABLE_LEGACY_WIN32))
  static CacheState Cache;
#else
  static thread_local CacheState Cache;
#endif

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

  // AAPCS volatile bit-fields can use a separate container and offset from the
  // ordinary field access. A typedef view with the opposite effective order
  // must mirror both descriptions; adjusting only Offset makes volatile loads
  // and stores address the wrong bits while non-volatile accesses appear fine.
  if (Adjusted.VolatileStorageSize != 0)
    Adjusted.VolatileOffset =
        Adjusted.VolatileStorageSize -
        (Adjusted.VolatileOffset + Adjusted.Size);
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

} // namespace clang::CodeGen::scalar_storage_order_detail

#endif // LLVM_CLANG_LIB_CODEGEN_SCALARSTORAGEORDERCODEGEN_H
