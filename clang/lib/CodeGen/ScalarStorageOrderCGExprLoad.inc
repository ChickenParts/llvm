/// Load the complete reversed object representation of a padded floating type.
/// Return the still-byte-reversed SSA-width value; the preserved lvalue wrapper
/// immediately applies emitScalarByteSwap to obtain the logical value.
static llvm::Value *emitScalarStorageOrderLoad(
    CodeGenFunction &CGF, LValue LV, SourceLocation Loc, Address Addr,
    bool Volatile, QualType Ty, LValueBaseInfo BaseInfo,
    TBAAAccessInfo TBAAInfo, bool IsNontemporal) {
  llvm::Type *ValueType = CGF.ConvertType(getUnqualifiedScalarStorageType(Ty));
  if (!LV.isReverseScalarStorageOrder())
    return CGF.EmitLoadOfScalar(Addr, Volatile, Ty, Loc, BaseInfo, TBAAInfo,
                                IsNontemporal);

  if (!hasPaddedFloatingStorage(CGF, Ty, ValueType)) {
    if (Ty->isAtomicType()) {
      llvm::Value *Raw =
          CGF.EmitLoadOfScalar(Addr, Volatile, Ty, Loc, BaseInfo, TBAAInfo,
                               IsNontemporal);
      emitLogicalRangeCheck(CGF, Raw, Ty, Loc);
      return Raw;
    }
    return emitReverseScalarStorageOrderLoad(CGF, Addr, Volatile, Ty, Loc,
                                             TBAAInfo, IsNontemporal);
  }

  if (auto *GV = llvm::dyn_cast<llvm::GlobalValue>(Addr.getBasePointer()))
    if (GV->isThreadLocal())
      Addr = Addr.withPointer(CGF.Builder.CreateThreadLocalAddress(GV),
                              NotKnownNonNull);

  const uint64_t StorageBits = CGF.getContext().getTypeSize(Ty);
  const uint64_t ValueBits =
      ValueType->getPrimitiveSizeInBits().getFixedValue();
  llvm::IntegerType *StorageType =
      llvm::IntegerType::get(CGF.getLLVMContext(), StorageBits);
  llvm::IntegerType *ValueIntegerType =
      llvm::IntegerType::get(CGF.getLLVMContext(), ValueBits);

  Address StorageAddress = Addr.withElementType(StorageType);
  llvm::Value *Bits;
  if (Ty->isAtomicType()) {
    Bits = emitScalarStorageOrderAtomicLoadBits(
        CGF, StorageAddress, StorageBits, Volatile, TBAAInfo,
        IsNontemporal);
  } else {
    llvm::LoadInst *Load = CGF.Builder.CreateLoad(StorageAddress, Volatile,
                                                  "sso.padded.load");
    if (IsNontemporal) {
      llvm::MDNode *Node = llvm::MDNode::get(
          Load->getContext(),
          llvm::ConstantAsMetadata::get(CGF.Builder.getInt32(1)));
      Load->setMetadata(llvm::LLVMContext::MD_nontemporal, Node);
    }
    CGF.CGM.DecorateInstructionWithTBAA(Load, TBAAInfo);
    Bits = Load;
  }

  const uint64_t PaddingBits = StorageBits - ValueBits;
  // In a native object the x87-style value occupies the low integer bits on a
  // little-endian target and the high integer bits on a big-endian target.
  // Reversed storage exchanges those positions.
  if (CGF.CGM.getDataLayout().isLittleEndian())
    Bits = CGF.Builder.CreateLShr(Bits, PaddingBits, "sso.padded.unpad");
  Bits = CGF.Builder.CreateTrunc(Bits, ValueIntegerType,
                                 "sso.padded.value.bits");
  return CGF.Builder.CreateBitCast(Bits, ValueType,
                                   "sso.padded.value");
}

