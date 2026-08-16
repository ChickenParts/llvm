namespace clang::CodeGen::scalar_storage_order_detail {

static QualType getUnqualifiedScalarStorageType(QualType Ty) {
  if (const auto *Atomic = Ty->getAs<AtomicType>())
    Ty = Atomic->getValueType();
  return Ty;
}

static bool hasPaddedFloatingStorage(CodeGenFunction &CGF, QualType Ty,
                                     llvm::Type *ValueType) {
  Ty = getUnqualifiedScalarStorageType(Ty);
  if (!Ty->isRealFloatingType() || !ValueType ||
      !ValueType->isFloatingPointTy())
    return false;

  llvm::TypeSize ValueSize = ValueType->getPrimitiveSizeInBits();
  if (ValueSize.isScalable())
    return false;

  const uint64_t ValueBits = ValueSize.getFixedValue();
  const uint64_t StorageBits = CGF.getContext().getTypeSize(Ty);
  return ValueBits != 0 && ValueBits % 8 == 0 && StorageBits % 8 == 0 &&
         StorageBits > ValueBits;
}

static bool needsLogicalRangeCheck(CodeGenFunction &CGF, QualType Ty) {
  Ty = getUnqualifiedScalarStorageType(Ty);
  const bool IsBool =
      Ty->hasBooleanRepresentation() && !Ty->isVectorType();
  return (IsBool && CGF.SanOpts.has(SanitizerKind::Bool)) ||
         (Ty->isEnumeralType() && CGF.SanOpts.has(SanitizerKind::Enum));
}

static void emitLogicalRangeCheck(CodeGenFunction &CGF, llvm::Value *Raw,
                                  QualType Ty, SourceLocation Loc) {
  if (!needsLogicalRangeCheck(CGF, Ty))
    return;
  llvm::Value *Logical = CGF.emitScalarByteSwap(Raw, Ty);
  CGF.EmitScalarRangeCheck(Logical, getUnqualifiedScalarStorageType(Ty), Loc);
}

/// Load a reverse-order non-padded scalar without attaching range information
/// to its encoded memory representation. Bool/enum sanitizers are evaluated on
/// the decoded logical value; the preserved simple-lvalue wrapper performs the
/// final decode returned to the caller.
static llvm::Value *emitReverseScalarStorageOrderLoad(
    CodeGenFunction &CGF, Address Addr, bool Volatile, QualType Ty,
    SourceLocation Loc, TBAAAccessInfo TBAAInfo, bool IsNontemporal) {
  if (auto *GV = llvm::dyn_cast<llvm::GlobalValue>(Addr.getBasePointer()))
    if (GV->isThreadLocal())
      Addr = Addr.withPointer(CGF.Builder.CreateThreadLocalAddress(GV),
                              NotKnownNonNull);

  Addr = Addr.withElementType(CGF.ConvertTypeForMem(Ty));
  llvm::LoadInst *Load =
      CGF.Builder.CreateLoad(Addr, Volatile, "sso.raw.load");
  if (IsNontemporal) {
    llvm::MDNode *Node = llvm::MDNode::get(
        Load->getContext(),
        llvm::ConstantAsMetadata::get(CGF.Builder.getInt32(1)));
    Load->setMetadata(llvm::LLVMContext::MD_nontemporal, Node);
  }
  CGF.CGM.DecorateInstructionWithTBAA(Load, TBAAInfo);

  llvm::Value *Raw = CGF.EmitFromMemory(Load, Ty);
  emitLogicalRangeCheck(CGF, Raw, Ty, Loc);
  return Raw;
}

