#!/usr/bin/env python3
from pathlib import Path
import re

ROOT=Path.cwd()
def read(p): return (ROOT/p).read_text()
def write(p,s): (ROOT/p).write_text('\n'.join(l.rstrip() for l in s.splitlines())+'\n')
def remove(p):
 q=ROOT/p
 if q.exists(): q.unlink()
def rep(s,old,new,name):
 n=s.count(old)
 if n!=1: raise RuntimeError(f'{name}: expected 1, got {n}')
 return s.replace(old,new,1)
def sub(s,pat,repl,name):
 out,n=re.subn(pat,repl,s,count=1,flags=re.S|re.M)
 if n!=1: raise RuntimeError(f'{name}: expected 1, got {n}')
 return out

APPEND_FIELD = r'''bool ConstStructBuilder::AppendField(
    const FieldDecl *Field, uint64_t FieldOffset, llvm::Constant *InitCst,
    bool AllowOverwrite) {
  const ASTContext &Context = CGM.getContext();
  const RecordDecl *Record = Field->getParent();
  if (scalar_storage_order_detail::hasReverseOrder(CGM, Record))
    InitCst = scalar_storage_order_detail::convertConstantForStorageOrder(
        CGM, Field->getType(), InitCst);

  CharUnits FieldOffsetInChars = Context.toCharUnitsFromBits(FieldOffset);
  return AppendBytes(FieldOffsetInChars, InitCst, AllowOverwrite);
}
'''

APPEND_BITFIELD = r'''bool ConstStructBuilder::AppendBitField(const FieldDecl *Field,
                                        uint64_t FieldOffset,
                                        llvm::Constant *C,
                                        bool AllowOverwrite) {
  (void)FieldOffset;

  llvm::ConstantInt *CI = llvm::dyn_cast<llvm::ConstantInt>(C);
  if (!CI) {
    // Constants for long _BitInt types can be split into individual bytes.
    // Fold those bytes back into an integer before placing the bit-field.
    llvm::Type *LoadType =
        CGM.getTypes().convertTypeForLoadStore(Field->getType(), C->getType());
    llvm::Constant *FoldedConstant = llvm::ConstantFoldLoadFromConst(
        C, LoadType, llvm::APInt::getZero(32), CGM.getDataLayout());
    CI = llvm::dyn_cast_if_present<llvm::ConstantInt>(FoldedConstant);
    if (!CI)
      return false;
  }

  const RecordDecl *Record = Field->getParent();
  const CGRecordLayout &Layout = CGM.getTypes().getCGRecordLayout(Record);
  CGBitFieldInfo Info = scalar_storage_order_detail::getConstantBitFieldInfo(
      CGM, Record, Layout.getBitFieldInfo(Field));
  llvm::APInt FieldValue = CI->getValue();

  if (Info.Size > FieldValue.getBitWidth())
    FieldValue = FieldValue.zext(Info.Size);
  else if (Info.Size < FieldValue.getBitWidth())
    FieldValue = FieldValue.trunc(Info.Size);

  const uint64_t StorageBase =
      CGM.getContext().toBits(StartOffset + Info.StorageOffset);
  if (!scalar_storage_order_detail::hasReverseOrder(CGM, Record))
    return Builder.addBits(FieldValue, StorageBase + Info.Offset,
                           AllowOverwrite);

  // Runtime access inserts/extracts the field at Info.Offset in a canonical
  // storage integer and byte-swaps that complete integer. A cross-byte field
  // can therefore map to discontiguous physical bit ranges.
  constexpr uint64_t ByteWidth = 8;
  assert(Info.StorageSize % ByteWidth == 0 &&
         "scalar storage order requires byte-sized bit-field storage");
  const uint64_t StorageBytes = Info.StorageSize / ByteWidth;
  const bool TargetBigEndian = CGM.getDataLayout().isBigEndian();

  for (unsigned I = 0; I != Info.Size; ++I) {
    const uint64_t CanonicalBit = Info.Offset + I;
    const uint64_t CanonicalByte = CanonicalBit / ByteWidth;
    const uint64_t BitInByte = CanonicalBit % ByteWidth;
    assert(CanonicalByte < StorageBytes && "bit-field exceeds storage unit");

    const uint64_t PhysicalBit =
        TargetBigEndian
            ? CanonicalByte * ByteWidth + (ByteWidth - 1 - BitInByte)
            : (StorageBytes - 1 - CanonicalByte) * ByteWidth + BitInByte;
    llvm::APInt Bit(1, FieldValue[I] ? 1 : 0);
    if (!Builder.addBits(Bit, StorageBase + PhysicalBit, AllowOverwrite))
      return false;
  }

  return true;
}
'''

def main():
    s=read('clang/lib/CodeGen/CGExprConstant.inc')
    s=rep(s,'#include "ConstantEmitter.h"\n',
          '#include "ConstantEmitter.h"\n#include "ScalarStorageOrderConstant.h"\n',
          'constant helper include')
    s=sub(s,
      r'bool ConstStructBuilder::AppendField\(\n    const FieldDecl \*Field, uint64_t FieldOffset, llvm::Constant \*InitCst,\n    bool AllowOverwrite\) \{.*?\n\}\n\nbool ConstStructBuilder::AppendBytes',
      APPEND_FIELD+'\nbool ConstStructBuilder::AppendBytes',
      'AppendField direct')
    s=sub(s,
      r'bool ConstStructBuilder::AppendBitField\(const FieldDecl \*Field,.*?\n\}\nstatic bool EmitDesignatedInitUpdater',
      APPEND_BITFIELD+'\nstatic bool EmitDesignatedInitUpdater',
      'AppendBitField direct')
    s=rep(s,
'''static bool EmitDesignatedInitUpdater(ConstantEmitter &Emitter,
                                      ConstantAggregateBuilder &Const,
                                      CharUnits Offset, QualType Type,
                                      const InitListExpr *Updater) {
  if (Type->isRecordType())''',
'''static bool EmitDesignatedInitUpdater(ConstantEmitter &Emitter,
                                      ConstantAggregateBuilder &Const,
                                      CharUnits Offset, QualType Type,
                                      const InitListExpr *Updater) {
  scalar_storage_order_detail::ScopedConstantAggregateView View(Emitter.CGM,
                                                                 Type);
  if (Type->isRecordType())''',
      'designated updater scope')
    s=rep(s,
'''llvm::Constant *ConstStructBuilder::BuildStruct(ConstantEmitter &Emitter,
                                                const InitListExpr *ILE,
                                                QualType ValTy) {
  ConstantAggregateBuilder Const(Emitter.CGM);''',
'''llvm::Constant *ConstStructBuilder::BuildStruct(ConstantEmitter &Emitter,
                                                const InitListExpr *ILE,
                                                QualType ValTy) {
  scalar_storage_order_detail::ScopedConstantAggregateView View(Emitter.CGM,
                                                                 ValTy);
  ConstantAggregateBuilder Const(Emitter.CGM);''',
      'InitList BuildStruct scope')
    s=rep(s,
'''llvm::Constant *ConstStructBuilder::BuildStruct(ConstantEmitter &Emitter,
                                                const APValue &Val,
                                                QualType ValTy) {
  ConstantAggregateBuilder Const(Emitter.CGM);''',
'''llvm::Constant *ConstStructBuilder::BuildStruct(ConstantEmitter &Emitter,
                                                const APValue &Val,
                                                QualType ValTy) {
  scalar_storage_order_detail::ScopedConstantAggregateView View(Emitter.CGM,
                                                                 ValTy);
  ConstantAggregateBuilder Const(Emitter.CGM);''',
      'APValue BuildStruct scope')
    write('clang/lib/CodeGen/CGExprConstant.cpp',s)
    remove('clang/lib/CodeGen/CGExprConstant.inc')

if __name__=='__main__': main()
