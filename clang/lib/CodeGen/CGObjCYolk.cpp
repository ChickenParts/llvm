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
#include "CGObjCYolkSupport.h"
#include "CodeGenFunction.h"
#include "CodeGenModule.h"
#include "CodeGenTypes.h"
#include "clang/AST/ASTContext.h"
#include "clang/AST/DeclObjC.h"
#define YOLK_OBJC_ABI_CONSTANTS_ONLY
#include "clang/Basic/YolkObjCABI.h"
#undef YOLK_OBJC_ABI_CONSTANTS_ONLY
#include "llvm/ADT/SmallVector.h"
#include "llvm/IR/Constants.h"
#include "llvm/IR/GlobalVariable.h"
#include "llvm/ADT/Twine.h"
#include "llvm/IR/Module.h"
#include <algorithm>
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
  llvm::StructType *ProtocolMethodTy;
  llvm::StructType *ProtocolTy;
  llvm::StructType *ConformanceTy;
  llvm::StructType *CategoryTy;
  llvm::StructType *ModuleTy;

  llvm::SmallVector<llvm::Constant *, 16> Classes;
  llvm::SmallVector<llvm::Constant *, 16> Selectors;
  llvm::SmallVector<llvm::Constant *, 16> Protocols;
  llvm::SmallVector<llvm::Constant *, 16> Conformances;
  llvm::SmallVector<llvm::Constant *, 16> Categories;
  llvm::SmallVector<llvm::Constant *, 16> Strings;
  uint32_t Features = 0;
  std::map<std::pair<std::string, std::string>, llvm::GlobalVariable *>
      SelectorCells;
  std::map<const ObjCProtocolDecl *, llvm::GlobalVariable *>
      ProtocolDescriptors;
  std::map<std::string, llvm::GlobalVariable *> StringObjects;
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

  llvm::Constant *protocolMethod(const ObjCMethodDecl *D) {
    std::string Encoding = CGM.getContext().getObjCEncodingForMethodDecl(D);
    uint32_t Flags = (D->isClassMethod() ? 1U : 0U) |
                     (D->isOptional() ? 2U : 0U);
    return llvm::ConstantStruct::get(
        ProtocolMethodTy,
        {text(D->getSelector().getAsString()), text(Encoding),
         integer(I64, signatureHash(Encoding)), integer(I32, Flags),
         integer(I32, 0)});
  }

  llvm::GlobalVariable *emitProtocol(const ObjCProtocolDecl *D) {
    if (const ObjCProtocolDecl *Definition = D->getDefinition())
      D = Definition;
    else
      return nullptr; // A linked module may supply this named definition.

    const ObjCProtocolDecl *Canonical = D->getCanonicalDecl();
    std::string Name = D->getObjCRuntimeNameAsString().str();
    auto Found = ProtocolDescriptors.find(Canonical);
    if (Found != ProtocolDescriptors.end())
      return Found->second;

    llvm::SmallVector<llvm::Constant *, 8> InheritedNames;
    for (const ObjCProtocolDecl *Inherited : D->protocols())
      InheritedNames.push_back(text(Inherited->getObjCRuntimeNameAsString()));

    llvm::SmallVector<llvm::Constant *, 16> Methods;
    for (const ObjCMethodDecl *Method : D->methods())
      Methods.push_back(protocolMethod(Method));

    llvm::Constant *Desc = llvm::ConstantStruct::get(
        ProtocolTy,
        {text(Name), integer(I64, InheritedNames.size()),
         emitArray(PtrTy, InheritedNames, ".yolk.objc.protocol.refs"),
         integer(I64, Methods.size()),
         emitArray(ProtocolMethodTy, Methods,
                   ".yolk.objc.protocol.methods")});
    auto *GV = emitData(ProtocolTy, Desc, ".yolk.objc.protocol", false);
    ProtocolDescriptors.emplace(Canonical, GV);
    Protocols.push_back(GV);
    return GV;
  }

  template <typename ProtocolRange>
  void emitConformance(llvm::StringRef ClassName,
                       const ProtocolRange &ProtocolsRange) {
    llvm::SmallVector<llvm::Constant *, 8> Names;
    llvm::SmallVector<std::string, 8> Seen;
    for (const ObjCProtocolDecl *Protocol : ProtocolsRange) {
      std::string Name = Protocol->getObjCRuntimeNameAsString().str();
      if (std::find(Seen.begin(), Seen.end(), Name) != Seen.end())
        continue;
      Seen.push_back(Name);
      Names.push_back(text(Name));
    }
    if (Names.empty())
      return;

    llvm::Constant *Desc = llvm::ConstantStruct::get(
        ConformanceTy,
        {text(ClassName), integer(I64, Names.size()),
         emitArray(PtrTy, Names, ".yolk.objc.conformance.protocols")});
    Conformances.push_back(
        emitData(ConformanceTy, Desc, ".yolk.objc.conformance", false));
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
        ProtocolMethodTy(llvm::StructType::get(
            Ctx, {PtrTy, PtrTy, I64, I32, I32})),
        ProtocolTy(llvm::StructType::get(
            Ctx, {PtrTy, I64, PtrTy, I64, PtrTy})),
        ConformanceTy(llvm::StructType::get(Ctx, {PtrTy, I64, PtrTy})),
        CategoryTy(llvm::StructType::get(
            Ctx, {PtrTy, PtrTy, I32, I32, PtrTy, PtrTy})),
        ModuleTy(llvm::StructType::get(
            Ctx, {I32, I16, I16, I32, I32, I64, PtrTy, I64, PtrTy})) {
    // These type sizes/offsets are independently checked in
    // clang/Basic/YolkObjCABI.h, consumed under C23 and C++.
    const llvm::DataLayout &DL = M.getDataLayout();
    if (!isSupportedYolkTarget(CGM.getTriple(), CGM.getTarget().getLongWidth(),
                               DL.getPointerSize(), DL.isLittleEndian(),
                               CGM.getTarget().getABI()))
      unsupported("targets other than x86-64, AArch64, and RISC-V ELF LP64 "
                  "little-endian (RISC-V lp64/lp64d)");
  }

  llvm::Function *ModuleInitFunction() override {
    if (Finished)
      return nullptr;
    if (!Protocols.empty() || !Conformances.empty())
      Features |= YOLK_OBJC_FEATURE_PROTOCOLS;
    if (!Categories.empty())
      Features |= YOLK_OBJC_FEATURE_CATEGORIES;
    if (!Strings.empty())
      Features |= YOLK_OBJC_FEATURE_STRINGS;
    if (M.getNamedValue("yolk_objc_get_protocol_v1"))
      Features |= YOLK_OBJC_FEATURE_PROTOCOLS;
    if (M.getNamedValue("yolk_objc_set_property_v1"))
      Features |= YOLK_OBJC_FEATURE_PROPERTIES;
    if (M.getNamedValue("yolk_objc_global_block_class_v1") ||
        M.getNamedValue("yolk_objc_stack_block_class_v1") ||
        M.getNamedValue("yolk_objc_block_object_assign_v1") ||
        M.getNamedValue("yolk_objc_block_object_dispose_v1"))
      Features |= YOLK_OBJC_FEATURE_BLOCKS;
    if (M.getNamedValue("yolk_objc_enumerate_v1") ||
        M.getNamedValue("yolk_objc_enumeration_mutation_v1"))
      Features |= YOLK_OBJC_FEATURE_ENUMERATION;
    if (M.getNamedValue("yolk_objc_pool_push_v1") ||
        M.getNamedValue("yolk_objc_pool_pop_v1"))
      Features |= YOLK_OBJC_FEATURE_POOLS;
    if (Classes.empty() && Selectors.empty() && !Features)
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
                   integer(I32, 48), integer(I32, Features),
                   integer(I64, Classes.size()), ClassArray,
                   integer(I64, Selectors.size()), SelectorArray});
    auto *GV = emitData(ModuleTy, Desc, ".yolk.objc.module", false);
    CGM.addUsedGlobal(GV);
    auto EmitExtension = [&](uint32_t Kind,
                             llvm::ArrayRef<llvm::Constant *> Entries) {
      if (Entries.empty())
        return;
      auto *Ty = llvm::StructType::get(
          Ctx, {I32, I16, I16, I32, I32, PtrTy, I64, PtrTy});
      auto *Data = llvm::ConstantStruct::get(
          Ty, {integer(I32, YOLK_OBJC_ABI_V1_MAGIC), integer(I16, 1),
               integer(I16, 0), integer(I32, 40), integer(I32, Kind), GV,
               integer(I64, Entries.size()),
               emitArray(PtrTy, Entries, ".yolk.objc.extensionrefs")});
      CGM.addUsedGlobal(emitData(Ty, Data, ".yolk.objc.extension", false));
    };
    EmitExtension(YOLK_OBJC_FEATURE_PROTOCOLS, Protocols);
    EmitExtension(YOLK_OBJC_EXTENSION_CONFORMANCES, Conformances);
    EmitExtension(YOLK_OBJC_FEATURE_CATEGORIES, Categories);
    EmitExtension(YOLK_OBJC_FEATURE_STRINGS, Strings);
    // Freestanding Yolk performs image registration as a controlled boot
    // stage. It does NOT call a foreign Objective-C module constructor.
    return nullptr;
  }

  void GenerateClass(const ObjCImplementationDecl *OID) override {
    const ObjCInterfaceDecl *ID = OID->getClassInterface();
    const ObjCInterfaceDecl *Parent = ID->getSuperClass();
    ASTContext &AST = CGM.getContext();
    const ASTRecordLayout &Layout = AST.getASTObjCInterfaceLayout(ID);

    // all_referenced_protocols includes protocols adopted by class
    // extensions, which Clang merges into the interface's conformance set.
    emitConformance(ID->getName(), ID->all_referenced_protocols());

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
    // The compiler synthesizes this send for `for (... in collection)` and
    // has no ObjCMethodDecl to provide a statically checked method ABI. Route
    // that exact no-D case through the versioned, fully typed Yolk hook. A
    // source-declared method with the same selector keeps normal typed sends.
    if (!D && Sel.getAsString() ==
                  "countByEnumeratingWithState:objects:count:") {
      auto InvalidSend = [&]() {
        unsupported("malformed fast-enumeration hook arguments");
        return RValue::get(llvm::Constant::getNullValue(
            CGF.ConvertType(ResultType)));
      };

      if (CallArgs.size() != 3 || !ResultType->isIntegerType() ||
          !CallArgs[0].getType()->isPointerType() ||
          !CallArgs[1].getType()->isPointerType() ||
          !CallArgs[2].getType()->isIntegerType() || CallArgs[0].isAggregate() ||
          CallArgs[1].isAggregate() || CallArgs[2].isAggregate())
        return InvalidSend();

      llvm::Value *State = CallArgs[0].getRValue(CGF).getScalarVal();
      llvm::Value *Buffer = CallArgs[1].getRValue(CGF).getScalarVal();
      llvm::Value *Capacity = CallArgs[2].getRValue(CGF).getScalarVal();
      if (!State || !Buffer || !Capacity || !State->getType()->isPointerTy() ||
          !Buffer->getType()->isPointerTy() ||
          !Capacity->getType()->isIntegerTy())
        return InvalidSend();

      llvm::FunctionType *HookTy =
          llvm::FunctionType::get(I64, {PtrTy, PtrTy, PtrTy, I64}, false);
      llvm::FunctionCallee Hook = CGM.CreateRuntimeFunction(
          HookTy, "yolk_objc_enumerate_v1");

      llvm::BasicBlock *Nil = CGF.createBasicBlock("yolk.enumerate.nil");
      llvm::BasicBlock *Call = CGF.createBasicBlock("yolk.enumerate.call");
      llvm::BasicBlock *Done = CGF.createBasicBlock("yolk.enumerate.done");
      llvm::Value *IsNil = CGF.Builder.CreateICmpEQ(
          Receiver, llvm::Constant::getNullValue(Receiver->getType()));
      CGF.Builder.CreateCondBr(IsNil, Nil, Call);

      CGF.EmitBlock(Nil);
      llvm::BasicBlock *NilEnd = CGF.Builder.GetInsertBlock();
      CGF.Builder.CreateBr(Done);

      CGF.EmitBlock(Call);
      llvm::Value *Count = CGF.Builder.CreateCall(
          Hook, {CGF.Builder.CreateBitCast(Receiver, PtrTy),
                 CGF.Builder.CreateBitCast(State, PtrTy),
                 CGF.Builder.CreateBitCast(Buffer, PtrTy),
                 CGF.Builder.CreateZExtOrTrunc(Capacity, I64)});
      llvm::Type *CountTy = CGF.ConvertType(ResultType);
      if (Count->getType() != CountTy)
        Count = CGF.Builder.CreateIntCast(Count, CountTy, /*isSigned=*/false);
      llvm::BasicBlock *CallEnd = CGF.Builder.GetInsertBlock();
      CGF.Builder.CreateBr(Done);

      CGF.EmitBlock(Done);
      auto *Result = CGF.Builder.CreatePHI(CountTy, 2, "yolk.enumerate.count");
      Result->addIncoming(llvm::Constant::getNullValue(CountTy), NilEnd);
      Result->addIncoming(Count, CallEnd);
      return RValue::get(Result);
    }

    return emitMessage(CGF, Return, ResultType, Sel, Receiver, CallArgs,
                       nullptr, false, false, D);
  }

  RValue GenerateMessageSendSuper(CodeGenFunction &CGF, ReturnValueSlot Return,
                                  QualType ResultType, Selector Sel,
                                  const ObjCInterfaceDecl *LexicalClass,
                                  bool IsCategory, llvm::Value *Self,
                                  bool IsClassMessage, const CallArgList &CallArgs,
                                  const ObjCMethodDecl *D) override {
    (void)IsCategory;
    return emitMessage(CGF, Return, ResultType, Sel, Self, CallArgs,
                       LexicalClass, true, IsClassMessage, D);
  }

  void GenerateCategory(const ObjCCategoryImplDecl *D) override {
    const ObjCCategoryDecl *Category = D->getCategoryDecl();
    if (!Category) {
      unsupported("category implementation without a declaration",
                  D->getLocation());
      return;
    }

    const ObjCInterfaceDecl *Interface = D->getClassInterface();
    llvm::SmallVector<llvm::Constant *, 16> InstanceMethods;
    llvm::SmallVector<llvm::Constant *, 16> ClassMethods;
    for (const ObjCMethodDecl *Method : D->methods()) {
      if (Method->isDirectMethod()) {
        unsupported("direct category methods", Method->getLocation());
        continue;
      }
      (Method->isClassMethod() ? ClassMethods : InstanceMethods)
          .push_back(method(Method));
    }

    // The v1 conformance record is class keyed. Separate records for the
    // primary interface and each category are unioned by the runtime before
    // publication.
    emitConformance(Interface->getName(), Category->protocols());

    llvm::Constant *Desc = llvm::ConstantStruct::get(
        CategoryTy,
        {text(Interface->getName()), text(Category->getName()),
         integer(I32, InstanceMethods.size()),
         integer(I32, ClassMethods.size()),
         emitArray(MethodTy, InstanceMethods, ".yolk.objc.category.methods"),
         emitArray(MethodTy, ClassMethods, ".yolk.objc.category.methods")});
    Categories.push_back(
        emitData(CategoryTy, Desc, ".yolk.objc.category", false));
  }
  void RegisterAlias(const ObjCCompatibleAliasDecl *D) override {
    unsupported("class aliases", D->getLocation());
  }
  llvm::Constant *GetEHType(QualType) override {
    unsupported("Objective-C exceptions");
    return nullptr;
  }
  ConstantAddress GenerateConstantString(const StringLiteral *SL) override {
    auto *Ty = llvm::StructType::get(Ctx, {PtrTy, I32, I32, PtrTy, I64});
    std::string Bytes = SL->getString().str();
    auto Found = StringObjects.find(Bytes);
    if (Found != StringObjects.end())
      return ConstantAddress(Found->second, Ty, CGM.getPointerAlign());

    auto *ByteData = llvm::ConstantDataArray::getString(Ctx, Bytes);
    auto *Payload = emitData(ByteData->getType(), ByteData,
                             ".yolk.objc.string.bytes", false);
    auto *Object = emitData(
        Ty, llvm::ConstantStruct::get(
                Ty, {absent(), integer(I32, UINT32_MAX), integer(I32, 0),
                     Payload, integer(I64, Bytes.size())}),
        ".yolk.objc.string.object", true);
    llvm::StringRef Class = CGM.getLangOpts().ObjCConstantStringClass;
    if (Class.empty())
      Class = "YolkConstantString";
    auto *RecordTy = llvm::StructType::get(Ctx, {PtrTy, PtrTy});
    Strings.push_back(emitData(
        RecordTy, llvm::ConstantStruct::get(RecordTy, {text(Class), Object}),
        ".yolk.objc.string", false));
    StringObjects.emplace(std::move(Bytes), Object);
    return ConstantAddress(Object, Ty, CGM.getPointerAlign());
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
  llvm::Value *GenerateProtocolRef(CodeGenFunction &CGF,
                                   const ObjCProtocolDecl *D) override {
    llvm::FunctionType *LookupTy = llvm::FunctionType::get(
        PtrTy, {PtrTy}, false);
    return CGF.Builder.CreateCall(
        CGM.CreateRuntimeFunction(LookupTy, "yolk_objc_get_protocol_v1"),
        {text(D->getObjCRuntimeNameAsString())});
  }
  void GenerateProtocol(const ObjCProtocolDecl *D) override {
    emitProtocol(D);
  }
  llvm::Constant *GetOrEmitProtocol(const ObjCProtocolDecl *D) override {
    return emitProtocol(D);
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
    llvm::FunctionType *Ty =
        llvm::FunctionType::get(llvm::Type::getVoidTy(Ctx), {PtrTy}, false);
    return CGM.CreateRuntimeFunction(
        Ty, "yolk_objc_enumeration_mutation_v1");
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
  llvm::Constant *BuildGCBlockLayout(CodeGenModule &CGM,
                                     const CGBlockInfo &) override {
    unsupported("GC blocks");
    return llvm::Constant::getNullValue(CGM.Int8PtrTy);
  }
  llvm::Constant *BuildRCBlockLayout(CodeGenModule &CGM,
                                     const CGBlockInfo &) override {
    // Yolk's copy/dispose helpers describe every owned capture. The optional
    // legacy bitmap is therefore absent in ABI v1.
    return llvm::Constant::getNullValue(CGM.Int8PtrTy);
  }
  llvm::Constant *BuildByrefLayout(CodeGenModule &CGM, QualType) override {
    // The byref copy/dispose helpers carry ownership semantics in ABI v1;
    // no optional legacy layout bitmap is emitted.
    return llvm::Constant::getNullValue(CGM.Int8PtrTy);
  }
};

} // namespace

CGObjCRuntime *clang::CodeGen::CreateYolkObjCRuntime(CodeGenModule &CGM) {
  return new CGObjCYolk(CGM);
}
