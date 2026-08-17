//===--- CGAtomic.cpp - Emit LLVM IR for atomic operations ----------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Keep the upstream-sized implementation in CGAtomic.inc. The proxy below is
// substituted only in CodeGenFunction's compare-exchange and update entry
// points, where an lvalue still carries scalar_storage_order. Ordinary atomic
// lowering remains unchanged.
//
//===----------------------------------------------------------------------===//

#include "CGCall.h"
#include "CodeGenFunction.h"
#include "CodeGenModule.h"
#include "TargetInfo.h"
#include "clang/AST/ScalarStorageOrder.h"
#include "llvm/Support/AtomicOrdering.h"
#include <memory>

namespace {
class AtomicInfo;

class ScalarStorageOrderAtomicInfo {
  clang::CodeGen::CodeGenFunction &CGF;
  clang::CodeGen::LValue LogicalLValue;
  clang::CodeGen::LValue RawLValue;
  std::unique_ptr<AtomicInfo> Legacy;
  clang::QualType ValueType;
  uint64_t AtomicSizeInBits = 0;
  clang::CharUnits AtomicAlignment;
  bool Reverse = false;

  llvm::IntegerType *getRawType() const;
  clang::CodeGen::Address getRawAddress() const;
  clang::CodeGen::Address createRawTemporary(const llvm::Twine &Name) const;
  llvm::Value *getAtomicSizeValue() const;
  bool shouldUseLibcall() const;

  llvm::Value *loadRaw(llvm::AtomicOrdering Order, bool IsVolatile);
  std::pair<llvm::Value *, llvm::Value *>
  compareExchangeRaw(llvm::Value *Expected, llvm::Value *Desired,
                     llvm::AtomicOrdering Success,
                     llvm::AtomicOrdering Failure, bool IsVolatile,
                     bool IsWeak);

  clang::CodeGen::RValue decodeRaw(llvm::Value *Raw);
  llvm::Value *encodeRaw(clang::CodeGen::RValue Logical);
  void emitUpdate(
      llvm::AtomicOrdering Order,
      const llvm::function_ref<clang::CodeGen::RValue(
          clang::CodeGen::RValue)> &Update,
      bool IsVolatile);

public:
  ScalarStorageOrderAtomicInfo(clang::CodeGen::CodeGenFunction &CGF,
                               clang::CodeGen::LValue &LValue);
  ~ScalarStorageOrderAtomicInfo();

  std::pair<clang::CodeGen::RValue, llvm::Value *>
  EmitAtomicCompareExchange(
      clang::CodeGen::RValue Expected, clang::CodeGen::RValue Desired,
      llvm::AtomicOrdering Success =
          llvm::AtomicOrdering::SequentiallyConsistent,
      llvm::AtomicOrdering Failure =
          llvm::AtomicOrdering::SequentiallyConsistent,
      bool IsWeak = false);

  void EmitAtomicUpdate(
      llvm::AtomicOrdering Order,
      const llvm::function_ref<clang::CodeGen::RValue(
          clang::CodeGen::RValue)> &Update,
      bool IsVolatile);
  void EmitAtomicUpdate(llvm::AtomicOrdering Order,
                        clang::CodeGen::RValue UpdateValue,
                        bool IsVolatile);
};
} // namespace

// AtomicInfo must remain the original type while its declaration and methods are
// compiled. Four saved states let the included implementation switch to the
// proxy for CodeGenFunction::EmitAtomicCompareExchange, back to the original,
// then to the proxy again for CodeGenFunction::EmitAtomicUpdate.
#pragma push_macro("AtomicInfo")
#undef AtomicInfo
#define AtomicInfo ScalarStorageOrderAtomicInfo
#pragma push_macro("AtomicInfo")
#undef AtomicInfo
#pragma push_macro("AtomicInfo")
#define AtomicInfo ScalarStorageOrderAtomicInfo
#pragma push_macro("AtomicInfo")
#undef AtomicInfo

// The first two EmitAtomicCompareExchange occurrences are AtomicInfo's
// declaration and definition. The third is CodeGenFunction's entry point:
// activate the proxy there. The fourth is the call through the local Atomics
// object: restore the original type after that call has been parsed.
#pragma push_macro("EmitAtomicCompareExchange")
#undef EmitAtomicCompareExchange
#define EmitAtomicCompareExchange(...)                                      \
  EmitAtomicCompareExchange(__VA_ARGS__)                                    \
  _Pragma("pop_macro(\"EmitAtomicCompareExchange\")")                    \
  _Pragma("pop_macro(\"AtomicInfo\")")
#pragma push_macro("EmitAtomicCompareExchange")
#undef EmitAtomicCompareExchange
#define EmitAtomicCompareExchange(...)                                      \
  EmitAtomicCompareExchange(__VA_ARGS__)                                    \
  _Pragma("pop_macro(\"EmitAtomicCompareExchange\")")                    \
  _Pragma("pop_macro(\"AtomicInfo\")")
#pragma push_macro("EmitAtomicCompareExchange")
#undef EmitAtomicCompareExchange
#define EmitAtomicCompareExchange(...)                                      \
  EmitAtomicCompareExchange(__VA_ARGS__)                                    \
  _Pragma("pop_macro(\"EmitAtomicCompareExchange\")")
#pragma push_macro("EmitAtomicCompareExchange")
#undef EmitAtomicCompareExchange
#define EmitAtomicCompareExchange(...)                                      \
  EmitAtomicCompareExchange(__VA_ARGS__)                                    \
  _Pragma("pop_macro(\"EmitAtomicCompareExchange\")")

// The third emitAtomicRMWInst occurrence is its CodeGenFunction method
// definition, immediately before CodeGenFunction::EmitAtomicUpdate. Use that
// unique point to expose the proxy only to the update entry point.
#pragma push_macro("emitAtomicRMWInst")
#undef emitAtomicRMWInst
#define emitAtomicRMWInst(...)                                              \
  emitAtomicRMWInst(__VA_ARGS__)                                            \
  _Pragma("pop_macro(\"emitAtomicRMWInst\")")                            \
  _Pragma("pop_macro(\"AtomicInfo\")")
#pragma push_macro("emitAtomicRMWInst")
#undef emitAtomicRMWInst
#define emitAtomicRMWInst(...)                                              \
  emitAtomicRMWInst(__VA_ARGS__)                                            \
  _Pragma("pop_macro(\"emitAtomicRMWInst\")")
#pragma push_macro("emitAtomicRMWInst")
#undef emitAtomicRMWInst
#define emitAtomicRMWInst(...)                                              \
  emitAtomicRMWInst(__VA_ARGS__)                                            \
  _Pragma("pop_macro(\"emitAtomicRMWInst\")")

// EmitAtomicInit has one earlier call and then its definition immediately after
// EmitAtomicUpdate. Restore AtomicInfo at the definition boundary.
#pragma push_macro("EmitAtomicInit")
#undef EmitAtomicInit
#define EmitAtomicInit(...)                                                 \
  EmitAtomicInit(__VA_ARGS__)                                               \
  _Pragma("pop_macro(\"EmitAtomicInit\")")                               \
  _Pragma("pop_macro(\"AtomicInfo\")")
#pragma push_macro("EmitAtomicInit")
#undef EmitAtomicInit
#define EmitAtomicInit(...)                                                 \
  EmitAtomicInit(__VA_ARGS__)                                               \
  _Pragma("pop_macro(\"EmitAtomicInit\")")

#include "CGAtomic.inc"

namespace {

using namespace clang;
using namespace clang::CodeGen;

ScalarStorageOrderAtomicInfo::ScalarStorageOrderAtomicInfo(
    CodeGenFunction &CGF, LValue &LValue)
    : CGF(CGF), LogicalLValue(LValue), RawLValue(LValue) {
  QualType AtomicType = LValue.getType();
  if (const auto *Atomic = AtomicType->getAs<clang::AtomicType>())
    ValueType = Atomic->getValueType();
  else
    ValueType = AtomicType;

  // Scalar and complex reverse-order objects can both be decoded through an
  // LValue and re-encoded into their complete raw object representation.
  // Aggregate atomics retain Clang's ordinary lowering.
  Reverse = LValue.isSimple() && LValue.isReverseScalarStorageOrder() &&
            CGF.getEvaluationKind(ValueType) != TEK_Aggregate;

  RawLValue.setReverseScalarStorageOrder(false);
  Legacy = std::make_unique<AtomicInfo>(CGF, RawLValue);

  AtomicSizeInBits = CGF.getContext().getTypeSize(AtomicType);
  AtomicAlignment = LValue.getAlignment();
  if (AtomicAlignment.isZero())
    AtomicAlignment = CGF.getContext().getTypeAlignInChars(AtomicType);
}

ScalarStorageOrderAtomicInfo::~ScalarStorageOrderAtomicInfo() = default;

llvm::IntegerType *ScalarStorageOrderAtomicInfo::getRawType() const {
  return CGF.Builder.getIntNTy(AtomicSizeInBits);
}

Address ScalarStorageOrderAtomicInfo::getRawAddress() const {
  return LogicalLValue.getAddress().withElementType(getRawType());
}

Address ScalarStorageOrderAtomicInfo::createRawTemporary(
    const llvm::Twine &Name) const {
  return CGF.CreateTempAlloca(getRawType(), AtomicAlignment, Name);
}

llvm::Value *ScalarStorageOrderAtomicInfo::getAtomicSizeValue() const {
  CharUnits Size = CGF.getContext().toCharUnitsFromBits(AtomicSizeInBits);
  return CGF.CGM.getSize(Size);
}

bool ScalarStorageOrderAtomicInfo::shouldUseLibcall() const {
  return !CGF.getContext().getTargetInfo().hasBuiltinAtomic(
      AtomicSizeInBits, CGF.getContext().toBits(AtomicAlignment));
}

llvm::Value *
ScalarStorageOrderAtomicInfo::loadRaw(llvm::AtomicOrdering Order,
                                      bool IsVolatile) {
  if (!shouldUseLibcall()) {
    llvm::LoadInst *Load =
        CGF.Builder.CreateLoad(getRawAddress(), "sso.atomic.raw.load");
    Load->setAtomic(Order);
    Load->setVolatile(IsVolatile);
    CGF.CGM.DecorateInstructionWithTBAA(Load, LogicalLValue.getTBAAInfo());
    return Load;
  }

  Address Result = createRawTemporary("sso.atomic.raw.load.tmp");
  CallArgList Args;
  Args.add(RValue::get(getAtomicSizeValue()), CGF.getContext().getSizeType());
  Args.add(RValue::get(getRawAddress().emitRawPointer(CGF)),
           CGF.getContext().VoidPtrTy);
  Args.add(RValue::get(Result.emitRawPointer(CGF)),
           CGF.getContext().VoidPtrTy);
  Args.add(RValue::get(llvm::ConstantInt::get(
               CGF.IntTy, static_cast<int>(llvm::toCABI(Order)))),
           CGF.getContext().IntTy);
  (void)emitAtomicLibcall(CGF, "__atomic_load", CGF.getContext().VoidTy, Args);
  return CGF.Builder.CreateLoad(Result, "sso.atomic.raw.loaded");
}

std::pair<llvm::Value *, llvm::Value *>
ScalarStorageOrderAtomicInfo::compareExchangeRaw(
    llvm::Value *Expected, llvm::Value *Desired,
    llvm::AtomicOrdering Success, llvm::AtomicOrdering Failure,
    bool IsVolatile, bool IsWeak) {
  if (!shouldUseLibcall()) {
    llvm::AtomicCmpXchgInst *Inst = CGF.Builder.CreateAtomicCmpXchg(
        getRawAddress(), Expected, Desired, Success, Failure);
    Inst->setVolatile(IsVolatile);
    Inst->setWeak(IsWeak);
    return {
        CGF.Builder.CreateExtractValue(Inst, 0, "sso.atomic.observed"),
        CGF.Builder.CreateExtractValue(Inst, 1, "sso.atomic.success")};
  }

  Address ExpectedTemp = createRawTemporary("sso.atomic.expected.tmp");
  Address DesiredTemp = createRawTemporary("sso.atomic.desired.tmp");
  CGF.Builder.CreateStore(Expected, ExpectedTemp);
  CGF.Builder.CreateStore(Desired, DesiredTemp);

  CallArgList Args;
  Args.add(RValue::get(getAtomicSizeValue()), CGF.getContext().getSizeType());
  Args.add(RValue::get(getRawAddress().emitRawPointer(CGF)),
           CGF.getContext().VoidPtrTy);
  Args.add(RValue::get(ExpectedTemp.emitRawPointer(CGF)),
           CGF.getContext().VoidPtrTy);
  Args.add(RValue::get(DesiredTemp.emitRawPointer(CGF)),
           CGF.getContext().VoidPtrTy);
  Args.add(RValue::get(llvm::ConstantInt::get(
               CGF.IntTy, static_cast<int>(llvm::toCABI(Success)))),
           CGF.getContext().IntTy);
  Args.add(RValue::get(llvm::ConstantInt::get(
               CGF.IntTy, static_cast<int>(llvm::toCABI(Failure)))),
           CGF.getContext().IntTy);

  // The generic libcall has strong semantics. It is a valid implementation of
  // a weak source operation and avoids a target-specific spurious-failure loop.
  RValue Succeeded = emitAtomicLibcall(
      CGF, "__atomic_compare_exchange", CGF.getContext().BoolTy, Args);
  llvm::Value *Observed =
      CGF.Builder.CreateLoad(ExpectedTemp, "sso.atomic.observed");
  return {Observed, Succeeded.getScalarVal()};
}

RValue ScalarStorageOrderAtomicInfo::decodeRaw(llvm::Value *Raw) {
  Address Temp = createRawTemporary("sso.atomic.decode.tmp");
  CGF.Builder.CreateStore(Raw, Temp);

  Address ValueAddress = Temp.withElementType(CGF.ConvertTypeForMem(ValueType));
  LValue ValueLValue = CGF.MakeAddrLValue(ValueAddress, ValueType);
  ValueLValue.setReverseScalarStorageOrder(true);
  return CGF.EmitLoadOfLValue(ValueLValue, SourceLocation());
}

llvm::Value *ScalarStorageOrderAtomicInfo::encodeRaw(RValue Logical) {
  Address Temp = createRawTemporary("sso.atomic.encode.tmp");
  CGF.Builder.CreateMemSet(
      Temp.emitRawPointer(CGF), CGF.Builder.getInt8(0),
      CGF.getContext().toCharUnitsFromBits(AtomicSizeInBits).getQuantity(),
      AtomicAlignment.getAsAlign());

  Address ValueAddress = Temp.withElementType(CGF.ConvertTypeForMem(ValueType));
  LValue ValueLValue = CGF.MakeAddrLValue(ValueAddress, ValueType);
  ValueLValue.setReverseScalarStorageOrder(true);
  CGF.EmitStoreThroughLValue(Logical, ValueLValue);
  return CGF.Builder.CreateLoad(Temp, "sso.atomic.encoded");
}

std::pair<RValue, llvm::Value *>
ScalarStorageOrderAtomicInfo::EmitAtomicCompareExchange(
    RValue Expected, RValue Desired, llvm::AtomicOrdering Success,
    llvm::AtomicOrdering Failure, bool IsWeak) {
  if (!Reverse)
    return Legacy->EmitAtomicCompareExchange(Expected, Desired, Success,
                                             Failure, IsWeak);

  llvm::Value *ExpectedRaw = encodeRaw(Expected);
  llvm::Value *DesiredRaw = encodeRaw(Desired);
  auto Result = compareExchangeRaw(
      ExpectedRaw, DesiredRaw, Success, Failure,
      LogicalLValue.isVolatileQualified(), IsWeak);
  return {decodeRaw(Result.first), Result.second};
}

void ScalarStorageOrderAtomicInfo::emitUpdate(
    llvm::AtomicOrdering Order,
    const llvm::function_ref<RValue(RValue)> &Update, bool IsVolatile) {
  llvm::AtomicOrdering Failure =
      llvm::AtomicCmpXchgInst::getStrongestFailureOrdering(Order);
  llvm::Value *Initial = loadRaw(Failure, IsVolatile);

  llvm::BasicBlock *Entry = CGF.Builder.GetInsertBlock();
  llvm::BasicBlock *Loop = CGF.createBasicBlock("sso.atomic.update");
  llvm::BasicBlock *Exit = CGF.createBasicBlock("sso.atomic.update.exit");
  CGF.EmitBlock(Loop);

  llvm::PHINode *Expected =
      CGF.Builder.CreatePHI(getRawType(), 2, "sso.atomic.expected");
  Expected->addIncoming(Initial, Entry);

  RValue LogicalOld = decodeRaw(Expected);
  RValue LogicalNew = Update(LogicalOld);
  llvm::Value *Desired = encodeRaw(LogicalNew);

  auto Result = compareExchangeRaw(Expected, Desired, Order, Failure,
                                   IsVolatile, /*IsWeak=*/false);
  Expected->addIncoming(Result.first, CGF.Builder.GetInsertBlock());
  CGF.Builder.CreateCondBr(Result.second, Exit, Loop);
  CGF.EmitBlock(Exit, /*IsFinished=*/true);
}

void ScalarStorageOrderAtomicInfo::EmitAtomicUpdate(
    llvm::AtomicOrdering Order,
    const llvm::function_ref<RValue(RValue)> &Update, bool IsVolatile) {
  if (!Reverse) {
    Legacy->EmitAtomicUpdate(Order, Update, IsVolatile);
    return;
  }
  emitUpdate(Order, Update, IsVolatile);
}

void ScalarStorageOrderAtomicInfo::EmitAtomicUpdate(
    llvm::AtomicOrdering Order, RValue UpdateValue, bool IsVolatile) {
  if (!Reverse) {
    Legacy->EmitAtomicUpdate(Order, UpdateValue, IsVolatile);
    return;
  }

  emitUpdate(Order, [&](RValue) -> RValue { return UpdateValue; }, IsVolatile);
}

} // namespace
