/// Store a padded floating value after the preserved wrapper has byte-swapped
/// its SSA-width representation. Expand that value into the complete reversed
/// object representation, including the ABI padding bytes.
static void emitScalarStorageOrderStore(
    CodeGenFunction &CGF, LValue LV, llvm::Value *Value, Address Addr,
    bool Volatile, QualType Ty, LValueBaseInfo BaseInfo,
    TBAAAccessInfo TBAAInfo, bool IsInit, bool IsNontemporal) {
  if (!LV.isReverseScalarStorageOrder() ||
      !hasPaddedFloatingStorage(CGF, Ty, Value->getType())) {
    CGF.EmitStoreOfScalar(Value, Addr, Volatile, Ty, BaseInfo, TBAAInfo,
                          IsInit, IsNontemporal);
    return;
  }

  if (auto *GV = llvm::dyn_cast<llvm::GlobalValue>(Addr.getBasePointer()))
    if (GV->isThreadLocal())
      Addr = Addr.withPointer(CGF.Builder.CreateThreadLocalAddress(GV),
                              NotKnownNonNull);

  const uint64_t StorageBits = CGF.getContext().getTypeSize(Ty);
  const uint64_t ValueBits =
      Value->getType()->getPrimitiveSizeInBits().getFixedValue();
  const uint64_t PaddingBits = StorageBits - ValueBits;
  llvm::IntegerType *StorageType =
      llvm::IntegerType::get(CGF.getLLVMContext(), StorageBits);
  llvm::IntegerType *ValueIntegerType =
      llvm::IntegerType::get(CGF.getLLVMContext(), ValueBits);

  llvm::Value *Bits =
      CGF.Builder.CreateBitCast(Value, ValueIntegerType,
                                "sso.padded.value.bits");
  Bits = CGF.Builder.CreateZExt(Bits, StorageType, "sso.padded.extend");
  if (CGF.CGM.getDataLayout().isLittleEndian())
    Bits = CGF.Builder.CreateShl(Bits, PaddingBits, "sso.padded.pad");

  Address StorageAddress = Addr.withElementType(StorageType);
  if (Ty->isAtomicType() && !IsInit) {
    emitScalarStorageOrderAtomicStoreBits(
        CGF, StorageAddress, Bits, StorageBits, Volatile, TBAAInfo,
        IsNontemporal);
    return;
  }

  llvm::StoreInst *Store =
      CGF.Builder.CreateStore(Bits, StorageAddress, Volatile);
  CGF.addInstToCurrentSourceAtom(Store, Bits);

  if (IsNontemporal) {
    llvm::MDNode *Node = llvm::MDNode::get(
        Store->getContext(),
        llvm::ConstantAsMetadata::get(CGF.Builder.getInt32(1)));
    Store->setMetadata(llvm::LLVMContext::MD_nontemporal, Node);
  }
  CGF.CGM.DecorateInstructionWithTBAA(Store, TBAAInfo);
}

} // namespace clang::CodeGen::scalar_storage_order_detail
