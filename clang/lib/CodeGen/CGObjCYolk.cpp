//===-- CGObjCYolk.cpp - Native Yolk Objective-C v1 IRGen --------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// This is an independent compiler/runtime ABI. Nothing in this translation
// unit inherits from CGObjCGNU, copies its metadata, or calls libobjc.
//
// First slice: actual method definitions and compiler-computed class/ivar
// descriptors in the Yolk ELF sections. The freestanding loader's atomic
// publication, dynamic message calls and complete Objective-C syntax are
// separate gates. Unimplemented features are diagnosed rather than lowered
// to foreign ABIs. See ChickenParts/llvm#305.
//
//===----------------------------------------------------------------------===//

#include "CGObjCRuntime.h"
#include "CodeGenFunction.h"
#include "CodeGenModule.h"
#include "CodeGenTypes.h"
#include "clang/AST/ASTContext.h"
#include "clang/AST/DeclObjC.h"
#include "clang/Basic/YolkObjCABI.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/IR/Constants.h"
#include "llvm/IR/GlobalVariable.h"
#include "llvm/ADT/Twine.h"
#include "llvm/IR/Module.h"
#include <cstdint>
#include <map>
#include <string>
#include <utility>

using namespace clang;
using namespace clang::CodeGen;

namespace {

static uint64_t signatureHash(llvm::StringRef S) {
  // FNV-1a is deterministic across host platforms and cross-compilers.
  // The full encoding is also present: runtime must never trust the hash
  // without verifying the actual signature to reject collisions.
  uint64_t H = UINT64_C(14695981039346656037);
  for (unsigned char C : S.bytes()) {
    H ^= C;
    H *= UINT64_C(1099511628211);
  }
  return H;
}

class CGObjCYolk final : public CGObjCRuntime {
  llvm::Module &M;
  llvm::LLVMContext &Ctx;
  llvm::PointerType *PtrTy;
  llvm::IntegerType *I16;
  llvm::IntegerType *I32;
  llvm::IntegerType *I64;
  llvm::StructType *MethodTy;
  llvm::StructType *IvarTy;
  llvm::StructType *SelectorRefTy;
  llvm::StructType *ClassTy;
  llvm::StructType *ModuleTy;

  llvm::SmallVector<llvm::Constant *, 16> Classes;
  llvm::SmallVector<llvm::Constant *, 16> Selectors;
  std::map<std::pair<std::string, std::string>, llvm::GlobalVariable *>
      SelectorCells;
  bool Finished = false;

  llvm::Constant *integer(llvm::IntegerType *Ty, uint64_t V) const {
    return llvm::ConstantInt::get(Ty, V);
  }

  llvm::Constant *text(llvm::StringRef S) {
    return CGM.GetAddrOfConstantCString(S.str()).getPointer();
  }

  llvm::Constant *absent() const {
    return llvm::ConstantPointerNull::get(PtrTy);
  }

  llvm::GlobalVariable *emitData(llvm::Type *Ty, llvm::Constant *Init,
                                 llvm::StringRef Section, bool Writable) {
    auto *GV = new llvm::GlobalVariable(
        M, Ty, !Writable, llvm::GlobalValue::PrivateLinkage, Init,
        ".yolk.objc.data");
    GV->setSection(Section);
    GV->setAlignment(CGM.getPointerAlign().getAsAlign());
    return GV;
  }

  llvm::Constant *emitArray(llvm::Type *ElementTy,
                            llvm::ArrayRef<llvm::Constant *> Values,
                            llvm::StringRef Section) {
    if (Values.empty())
      return absent();
    auto *ArrayTy = llvm::ArrayType::get(ElementTy, Values.size());
    return emitData(ArrayTy, llvm::ConstantArray::get(ArrayTy, Values),
                    Section, false);
  }

  llvm::GlobalVariable *selector(Selector Sel, llvm::StringRef Encoding) {
    std::string Name = Sel.getAsString();
    std::pair<std::string, std::string> Key(Name, Encoding.str());
    auto Found = SelectorCells.find(Key);
    if (Found != SelectorCells.end())
      return Found->second;

    llvm::Constant *Init = llvm::ConstantStruct::get(
        SelectorRefTy,
        {text(Name), text(Encoding), absent(),
         integer(I64, signatureHash(Encoding))});
    auto *Cell = emitData(SelectorRefTy, Init, ".yolk.objc.selref", true);
    SelectorCells.emplace(std::move(Key), Cell);
    Selectors.push_back(Cell);
    return Cell;
  }

  llvm::Constant *method(const ObjCMethodDecl *D) {
    std::string Encoding = CGM.getContext().getObjCEncodingForMethodDecl(D);
    llvm::Function *Fn = GenerateMethod(D, D->getClassInterface());
    // Method metadata contains the *actual* compiler-generated method body,
    // not a mismatched objc_msg_lookup/objc_msgSend generic function pointer.
    return llvm::ConstantStruct::get(
        MethodTy, {text(D->getSelector().getAsString()), text(Encoding), Fn,
                   integer(I64, signatureHash(Encoding)),
                   integer(I32, 0), integer(I32, 0)});
  }

  void unsupported(llvm::StringRef Feature, SourceLocation Loc = {}) {
    CGM.Error(Loc,
              (llvm::Twine("Yolk Objective-C ABI v1: unsupported ") +
               Feature).str());
  }

public:
  explicit CGObjCYolk(CodeGenModule &CGM)
      : CGObjCRuntime(CGM), M(CGM.getModule()), Ctx(CGM.getLLVMContext()),
        PtrTy(llvm::PointerType::getUnqual(Ctx)),
        I16(llvm::Type::getInt16Ty(Ctx)),
        I32(llvm::Type::getInt32Ty(Ctx)),
        I64(llvm::Type::getInt64Ty(Ctx)),
        MethodTy(llvm::StructType::get(
            Ctx, {PtrTy, PtrTy, PtrTy, I64, I32, I32})),
        IvarTy(llvm::StructType::get(
            Ctx, {PtrTy, PtrTy, I64, I32, I32, I32, I32})),
        SelectorRefTy(llvm::StructType::get(
            Ctx, {PtrTy, PtrTy, PtrTy, I64})),
        ClassTy(llvm::StructType::get(
            Ctx, {PtrTy, PtrTy, I64, I32, I32, I32, I32, PtrTy, PtrTy, I32,
                  I32, PtrTy})),
        ModuleTy(llvm::StructType::get(
            Ctx, {I32, I16, I16, I32, I32, I64, PtrTy, I64, PtrTy})) {
    // These type sizes/offsets are independently checked in
    // clang/Basic/YolkObjCABI.h, consumed under C23 and C++.
    const llvm::DataLayout &DL = M.getDataLayout();
    if (CGM.getTriple().getArch() != llvm::Triple::x86_64 ||
        !CGM.getTriple().isOSBinFormatELF() ||
        CGM.getTarget().getLongWidth() != 64 ||
        DL.getPointerSize() != 8 || !DL.isLittleEndian())
      unsupported("targets other than x86-64 ELF LP64 little-endian");
  }

  llvm::Function *ModuleInitFunction() override {
    if (Finished || (Classes.empty() && Selectors.empty()))
      return nullptr;
    Finished = true;

    llvm::Constant *ClassArray = emitArray(
        PtrTy, Classes, ".yolk.objc.classrefs");
    llvm::Constant *SelectorArray = emitArray(
        PtrTy, Selectors, ".yolk.objc.selectorrefs");

    llvm::Constant *Desc = llvm::ConstantStruct::get(
        ModuleTy, {integer(I32, YOLK_OBJC_ABI_V1_MAGIC),
                   integer(I16, YOLK_OBJC_ABI_V1_MAJOR),
                   integer(I16, YOLK_OBJC_ABI_V1_MINOR),
                   integer(I32, 48), integer(I32, 0),
                   integer(I64, Classes.size()), ClassArray,
                   integer(I64, Selectors.size()), SelectorArray});
    auto *GV = emitData(ModuleTy, Desc, ".yolk.objc.module", false);
    CGM.addUsedGlobal(GV);
    // Freestanding Yolk performs image registration as a controlled boot
    // stage. It does NOT call a foreign Objective-C module constructor.
    return nullptr;
  }

  void GenerateClass(const ObjCImplementationDecl *OID) override {
    const ObjCInterfaceDecl *ID = OID->getClassInterface();
    const ObjCInterfaceDecl *Parent = ID->getSuperClass();
    ASTContext &AST = CGM.getContext();
    const ASTRecordLayout &Layout = AST.getASTObjCInterfaceLayout(ID);

    llvm::SmallVector<llvm::Constant *, 16> Ivars;
    for (const ObjCIvarDecl *IVD = ID->all_declared_ivar_begin(); IVD;
         IVD = IVD->getNextIvar()) {
      if (IVD->isBitField()) {
        unsupported("bit-field ivars", IVD->getLocation());
        continue;
      }
      std::string Encoding;
      AST.getObjCEncodingForType(IVD->getType(), Encoding, IVD);
      uint64_t ByteOffset = ComputeIvarBaseOffset(CGM, OID, IVD);
      uint64_t Size = AST.getTypeSizeInChars(IVD->getType()).getQuantity();
      uint64_t Alignment = AST.getTypeAlignInChars(IVD->getType()).getQuantity();
      if (Size > UINT32_MAX || Alignment > UINT32_MAX) {
        unsupported("oversized ivar", IVD->getLocation());
        continue;
      }
      Ivars.push_back(llvm::ConstantStruct::get(
          IvarTy, {text(IVD->getNameAsString()), text(Encoding),
                   integer(I64, ByteOffset), integer(I32, Size),
                   integer(I32, Alignment), integer(I32, 0), integer(I32, 0)}));
    }

    llvm::SmallVector<llvm::Constant *, 16> InstanceMethods;
    llvm::SmallVector<llvm::Constant *, 16> ClassMethods;
    for (auto It = OID->instmeth_begin(); It != OID->instmeth_end(); ++It)
      InstanceMethods.push_back(method(*It));
    for (auto It = OID->classmeth_begin(); It != OID->classmeth_end(); ++It)
      ClassMethods.push_back(method(*It));

    llvm::Constant *Desc = llvm::ConstantStruct::get(
        ClassTy,
        {text(ID->getNameAsString()),
         Parent ? text(Parent->getNameAsString()) : absent(),
         integer(I64, Layout.getSize().getQuantity()),
         integer(I32, Layout.getAlignment().getQuantity()),
         integer(I32, 0),
         integer(I32, InstanceMethods.size()),
         integer(I32, ClassMethods.size()),
         emitArray(MethodTy, InstanceMethods, ".yolk.objc.methods"),
         emitArray(MethodTy, ClassMethods, ".yolk.objc.methods"),
         integer(I32, Ivars.size()), integer(I32, 0),
         emitArray(IvarTy, Ivars, ".yolk.objc.ivars")});

    Classes.push_back(emitData(ClassTy, Desc, ".yolk.objc.class", false));
  }

  llvm::Function *GenerateMethod(const ObjCMethodDecl *D,
                                 const ObjCContainerDecl *Container) override {
    std::string Name = getSymbolNameForMethod(D);
    if (auto *Existing = M.getFunction(Name))
      return Existing;
    llvm::FunctionType *FunctionTy =
        CGM.getTypes().GetFunctionType(
            CGM.getTypes().arrangeObjCMethodDeclaration(D));
    return llvm::Function::Create(
        FunctionTy, llvm::GlobalVariable::InternalLinkage, Name, &M);
  }

  llvm::Value *GetClass(CodeGenFunction &CGF,
                        const ObjCInterfaceDecl *OID) override {
    llvm::FunctionType *Ty = llvm::FunctionType::get(
        PtrTy, {PtrTy}, false);
    return CGF.Builder.CreateCall(
        CGM.CreateRuntimeFunction(Ty, "yolk_objc_get_class_v1"),
        {text(OID->getNameAsString())});
  }

  llvm::Value *GetSelector(CodeGenFunction &CGF, Selector Sel) override {
    llvm::GlobalVariable *Cell = selector(Sel, "");
    llvm::Value *Field = CGF.Builder.CreateStructGEP(
        SelectorRefTy, Cell, 2);
    return CGF.Builder.CreateAlignedLoad(
        PtrTy, Field, CGF.getPointerAlign());
  }

  llvm::Value *GetSelector(CodeGenFunction &CGF,
                           const ObjCMethodDecl *D) override {
    std::string Encoding = CGM.getContext().getObjCEncodingForMethodDecl(D);
    llvm::GlobalVariable *Cell = selector(D->getSelector(), Encoding);
    llvm::Value *Field = CGF.Builder.CreateStructGEP(SelectorRefTy, Cell, 2);
    return CGF.Builder.CreateAlignedLoad(
        PtrTy, Field, CGF.getPointerAlign());
  }

  Address GetAddrOfSelector(CodeGenFunction &CGF, Selector Sel) override {
    llvm::GlobalVariable *Cell = selector(Sel, "");
    llvm::Value *Field = CGF.Builder.CreateStructGEP(SelectorRefTy, Cell, 2);
    return Address(Field, PtrTy, CGF.getPointerAlign());
  }

  llvm::Value *EmitIvarOffset(CodeGenFunction &CGF,
                              const ObjCInterfaceDecl *ID,
                              const ObjCIvarDecl *IVD) override {
    return llvm::ConstantInt::get(CGF.PtrDiffTy,
                                 ComputeIvarBaseOffset(CGM, ID, IVD));
  }

  LValue EmitObjCValueForIvar(CodeGenFunction &CGF, QualType ObjectTy,
                              llvm::Value *Base, const ObjCIvarDecl *IVD,
                              unsigned CVR) override {
    const ObjCInterfaceDecl *ID =
        ObjectTy->castAs<ObjCObjectType>()->getInterface();
    return EmitValueForIvarAtOffset(
        CGF, ID, Base, IVD, CVR, EmitIvarOffset(CGF, ID, IVD));
  }

  // Native runtime lookup resolves an address; Clang emits the method call
  // through getMessageSendInfo()'s EXACT target psABI classification. No
  // untyped variadic IMP call, GNU objc_msg_lookup or Apple objc_msgSend.
  RValue emitMessage(CodeGenFunction &CGF, ReturnValueSlot Return,
                     QualType ResultType, Selector Sel, llvm::Value *Receiver,
                     const CallArgList &CallArgs,
                     const ObjCInterfaceDecl *LexicalClass,
                     bool IsSuper, bool IsClassMessage,
                     const ObjCMethodDecl *D) {
    if (!D) {
      unsupported("untyped method dispatch");
      return RValue::get(nullptr);
    }
    if (D->getSelector() != Sel) {
      unsupported("selector/method signature mismatch", D->getLocation());
      return RValue::get(nullptr);
    }
    if (D->isDirectMethod() || D->hasParamDestroyedInCallee()) {
      unsupported("direct or consumed-argument dispatch", D->getLocation());
      return RValue::get(nullptr);
    }

    std::string Encoding = CGM.getContext().getObjCEncodingForMethodDecl(D);
    llvm::Value *Command = GetSelector(CGF, D);

    CallArgList ActualArgs;
    ActualArgs.add(RValue::get(Receiver), CGM.getContext().getObjCIdType());
    ActualArgs.add(RValue::get(Command),
                   CGM.getContext().getObjCSelType());
    ActualArgs.addFrom(CallArgs);
    MessageSendInfo MSI = getMessageSendInfo(D, ResultType, ActualArgs);

    auto ResolveAndCall = [&]() {
      llvm::Value *Imp;
      if (IsSuper) {
        if (!LexicalClass || !LexicalClass->getSuperClass()) {
          unsupported("super dispatch without a lexical parent",
                      D->getLocation());
          return RValue::get(nullptr);
        }

        llvm::FunctionType *ClassLookupTy =
            llvm::FunctionType::get(PtrTy, {PtrTy}, false);
        llvm::StringRef ClassName =
            LexicalClass->getSuperClass()->getName();
        llvm::Value *Parent = CGF.Builder.CreateCall(
            CGM.CreateRuntimeFunction(
                ClassLookupTy, IsClassMessage
                                   ? "yolk_objc_get_metaclass_v1"
                                   : "yolk_objc_get_class_v1"),
            {text(ClassName)});
        llvm::FunctionType *ResolveTy = llvm::FunctionType::get(
            PtrTy, {PtrTy, PtrTy, PtrTy, PtrTy, I64}, false);
        Imp = CGF.Builder.CreateCall(
            CGM.CreateRuntimeFunction(
                ResolveTy, "yolk_objc_resolve_super_v1"),
            {Receiver, Parent, Command, text(Encoding),
             integer(I64, signatureHash(Encoding))});
      } else {
        llvm::FunctionType *ResolveTy = llvm::FunctionType::get(
            PtrTy, {PtrTy, PtrTy, PtrTy, I64}, false);
        Imp = CGF.Builder.CreateCall(
            CGM.CreateRuntimeFunction(ResolveTy, "yolk_objc_resolve_v1"),
            {Receiver, Command, text(Encoding),
             integer(I64, signatureHash(Encoding))});
      }

      CGCallee Callee(CGCalleeInfo(), Imp);
      return CGF.EmitCall(MSI.CallInfo, Callee, Return, ActualArgs);
    };

    // [super ...] is sent to an already-live self and cannot target nil.
    if (IsSuper)
      return ResolveAndCall();

    // Nil receivers are handled *before* resolver invocation, with the
    // actual return type (including aggregate/complex). A universal nil IMP
    // would corrupt FP, sret, and potentially variadic calling conventions.
    llvm::BasicBlock *Nil = CGF.createBasicBlock("yolk.nil");
    llvm::BasicBlock *Send = CGF.createBasicBlock("yolk.send");
    llvm::BasicBlock *Done = CGF.createBasicBlock("yolk.done");

    CGF.Builder.CreateCondBr(
        CGF.Builder.CreateICmpEQ(
            Receiver, llvm::Constant::getNullValue(Receiver->getType())),
        Nil, Send);
    CGF.EmitBlock(Send);
    RValue Result = ResolveAndCall();
    llvm::BasicBlock *SendEnd = CGF.Builder.GetInsertBlock();
    CGF.Builder.CreateBr(Done);

    CGF.EmitBlock(Nil);
    if (Result.isAggregate())
      CGF.EmitNullInitialization(Result.getAggregateAddress(), ResultType);
    llvm::BasicBlock *NilEnd = CGF.Builder.GetInsertBlock();
    CGF.Builder.CreateBr(Done);

    CGF.EmitBlock(Done);
    if (Result.isScalar()) {
      if (llvm::Value *V = Result.getScalarVal()) {
        auto *Phi = CGF.Builder.CreatePHI(V->getType(), 2);
        Phi->addIncoming(V, SendEnd);
        Phi->addIncoming(llvm::Constant::getNullValue(V->getType()), NilEnd);
        return RValue::get(Phi);
      }
    } else if (Result.isComplex()) {
      auto Values = Result.getComplexVal();
      auto *Real = CGF.Builder.CreatePHI(Values.first->getType(), 2);
      Real->addIncoming(Values.first, SendEnd);
      Real->addIncoming(llvm::Constant::getNullValue(Values.first->getType()),
                        NilEnd);
      auto *Imag = CGF.Builder.CreatePHI(Values.second->getType(), 2);
      Imag->addIncoming(Values.second, SendEnd);
      Imag->addIncoming(llvm::Constant::getNullValue(Values.second->getType()),
                        NilEnd);
      return RValue::getComplex(Real, Imag);
    }
    return Result;
  }

  RValue GenerateMessageSend(CodeGenFunction &CGF, ReturnValueSlot Return,
                             QualType ResultType, Selector Sel,
                             llvm::Value *Receiver,
                             const CallArgList &CallArgs,
                             const ObjCInterfaceDecl *,
                             const ObjCMethodDecl *D) override {
    return emitMessage(CGF, Return, ResultType, Sel, Receiver, CallArgs,
                       nullptr, false, false, D);
  }

  RValue GenerateMessageSendSuper(CodeGenFunction &CGF, ReturnValueSlot Return,
                                  QualType ResultType, Selector Sel,
                                  const ObjCInterfaceDecl *LexicalClass,
                                  bool IsCategory, llvm::Value *Self,
                                  bool IsClassMessage, const CallArgList &CallArgs,
                                  const ObjCMethodDecl *D) override {
    if (IsCategory) {
      unsupported("super dispatch from categories",
                  D ? D->getLocation() : SourceLocation());
      return RValue::get(nullptr);
    }
    return emitMessage(CGF, Return, ResultType, Sel, Self, CallArgs,
                       LexicalClass, true, IsClassMessage, D);
  }

  void GenerateCategory(const ObjCCategoryImplDecl *D) override {
    unsupported("categories", D->getLocation());
  }
  void RegisterAlias(const ObjCCompatibleAliasDecl *D) override {
    unsupported("class aliases", D->getLocation());
  }
  llvm::Constant *GetEHType(QualType) override {
    unsupported("Objective-C exceptions");
    return nullptr;
  }
  ConstantAddress GenerateConstantString(const StringLiteral *) override {
    unsupported("Objective-C constant objects");
    return CGM.GetAddrOfConstantCString("");
  }
  ConstantAddress GenerateConstantNumber(bool, const QualType &) override {
    unsupported("Objective-C number literals");
    return CGM.GetAddrOfConstantCString("");
  }
  ConstantAddress GenerateConstantNumber(const llvm::APSInt &,
                                         const QualType &) override {
    unsupported("Objective-C number literals");
    return CGM.GetAddrOfConstantCString("");
  }
  ConstantAddress GenerateConstantNumber(const llvm::APFloat &,
                                         const QualType &) override {
    unsupported("Objective-C floating-point number literals");
    return CGM.GetAddrOfConstantCString("");
  }
  ConstantAddress
  GenerateConstantArray(const ArrayRef<llvm::Constant *> &) override {
    unsupported("Objective-C array literals");
    return CGM.GetAddrOfConstantCString("");
  }
  ConstantAddress GenerateConstantDictionary(
      const ObjCDictionaryLiteral *,
      ArrayRef<std::pair<llvm::Constant *, llvm::Constant *>>) override {
    unsupported("Objective-C dictionary literals");
    return CGM.GetAddrOfConstantCString("");
  }
  llvm::Value *GenerateProtocolRef(CodeGenFunction &,
                                   const ObjCProtocolDecl *D) override {
    unsupported("protocol references", D->getLocation());
    return absent();
  }
  void GenerateProtocol(const ObjCProtocolDecl *D) override {
    unsupported("protocols", D->getLocation());
  }
  llvm::Constant *GetOrEmitProtocol(const ObjCProtocolDecl *D) override {
    unsupported("protocol references", D->getLocation());
    return nullptr;
  }
  void GenerateDirectMethodsPreconditionCheck(CodeGenFunction &,
                                                llvm::Function *,
                                                const ObjCMethodDecl *D,
                                                const ObjCContainerDecl *) override {
    unsupported("objc_direct methods", D->getLocation());
  }
  void GenerateDirectMethodPrologue(CodeGenFunction &, llvm::Function *,
                                    const ObjCMethodDecl *D,
                                    const ObjCContainerDecl *) override {
    unsupported("objc_direct methods", D->getLocation());
  }
  llvm::FunctionCallee GetPropertyGetFunction() override {
    unsupported("property getters");
    return {};
  }
  llvm::FunctionCallee GetPropertySetFunction() override {
    unsupported("property setters");
    return {};
  }
  llvm::FunctionCallee GetOptimizedPropertySetFunction(bool, bool) override {
    unsupported("optimized property setters");
    return {};
  }
  llvm::FunctionCallee GetGetStructFunction() override {
    unsupported("aggregate property getters");
    return {};
  }
  llvm::FunctionCallee GetSetStructFunction() override {
    unsupported("aggregate property setters");
    return {};
  }
  llvm::FunctionCallee GetCppAtomicObjectSetFunction() override {
    unsupported("C++ atomic object property setters");
    return {};
  }
  llvm::FunctionCallee GetCppAtomicObjectGetFunction() override {
    unsupported("C++ atomic object property getters");
    return {};
  }
  llvm::FunctionCallee EnumerationMutationFunction() override {
    unsupported("fast enumeration");
    return {};
  }
  void EmitSynchronizedStmt(CodeGenFunction &,
                            const ObjCAtSynchronizedStmt &) override {
    unsupported("@synchronized");
  }
  void EmitTryStmt(CodeGenFunction &, const ObjCAtTryStmt &) override {
    unsupported("@try");
  }
  void EmitThrowStmt(CodeGenFunction &, const ObjCAtThrowStmt &,
                     bool) override {
    unsupported("@throw");
  }
  llvm::Value *EmitObjCWeakRead(CodeGenFunction &, Address) override {
    unsupported("weak references");
    return absent();
  }
  void EmitObjCWeakAssign(CodeGenFunction &, llvm::Value *, Address) override {
    unsupported("weak references");
  }
  void EmitObjCGlobalAssign(CodeGenFunction &, llvm::Value *, Address,
                            bool) override {
    unsupported("GC assignments");
  }
  void EmitObjCIvarAssign(CodeGenFunction &, llvm::Value *, Address,
                          llvm::Value *) override {
    unsupported("GC assignments");
  }
  void EmitObjCStrongCastAssign(CodeGenFunction &, llvm::Value *,
                                Address) override {
    unsupported("GC assignments");
  }
  void EmitGCMemmoveCollectable(CodeGenFunction &, Address, Address,
                                llvm::Value *) override {
    unsupported("GC memmove");
  }
  llvm::Constant *BuildGCBlockLayout(CodeGenModule &,
                                     const CGBlockInfo &) override {
    unsupported("GC blocks");
    return nullptr;
  }
  llvm::Constant *BuildRCBlockLayout(CodeGenModule &,
                                     const CGBlockInfo &) override {
    unsupported("blocks");
    return nullptr;
  }
  llvm::Constant *BuildByrefLayout(CodeGenModule &, QualType) override {
    unsupported("blocks byref");
    return nullptr;
  }
};

} // namespace

CGObjCRuntime *clang::CodeGen::CreateYolkObjCRuntime(CodeGenModule &CGM) {
  return new CGObjCYolk(CGM);
}
