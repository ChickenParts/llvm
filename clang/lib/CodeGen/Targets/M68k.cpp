//===- M68k.cpp -----------------------------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "ABIInfoImpl.h"
#include "TargetInfo.h"
#include "clang/AST/RecordLayout.h"

using namespace clang;
using namespace clang::CodeGen;

//===----------------------------------------------------------------------===//
// M68k ABI Implementation
//===----------------------------------------------------------------------===//

namespace {

class M68kABIInfo : public DefaultABIInfo {
  bool isRegisterMode(QualType Ty) const {
    ASTContext &Context = getContext();
    if (const auto *AT = Context.getAsConstantArrayType(Ty)) {
      uint64_t Size = Context.getTypeSize(Ty);
      return (Size == 8 || Size == 16 || Size == 32 || Size == 64) &&
             (Size == 8 || Context.getTypeAlign(Ty) >= 16) &&
             isRegisterMode(AT->getElementType());
    }
    if (const auto *RT = Ty->getAs<RecordType>()) {
      const RecordDecl *RD = RT->getDecl()->getDefinition();
      if (!RD || RD->hasFlexibleArrayMember() || RD->hasAttr<PackedAttr>() ||
          RD->hasAttr<MaxFieldAlignmentAttr>())
        return false;
      // Do not extend the register-result rule to byte-aligned member
      // layouts until their original compiler return modes are qualified.
      if (Context.getASTRecordLayout(RD).getUnadjustedAlignment() <
          CharUnits::fromQuantity(2))
        return false;
      if (const auto *CXXRD = dyn_cast<CXXRecordDecl>(RD))
        if (CXXRD->getNumBases() || CXXRD->isDynamicClass())
          return false;
      uint64_t Size = Context.getTypeSize(Ty);
      if ((Size != 8 && Size != 16 && Size != 32 && Size != 64) ||
          Context.getTypeAlign(Ty) < 16)
        return false;
      for (const FieldDecl *Field : RD->fields())
        if (Field->isBitField() || Field->hasAttr<PackedAttr>() ||
            !isRegisterMode(Field->getType()))
          return false;
      return true;
    }
    // Only ordinary scalar modes with known size and representation.
    return !Ty->isBitIntType() &&
           (Ty->isIntegerType() || Ty->isPointerType() ||
            Ty->isRealFloatingType()) &&
           Context.getTypeSize(Ty) <= 64;
  }

public:
  using DefaultABIInfo::DefaultABIInfo;

  void computeInfo(CGFunctionInfo &FI) const override {
    if (!getCXXABI().classifyReturnType(FI)) {
      QualType RetTy = FI.getReturnType();
      if (FI.getCallingConvention() == llvm::CallingConv::C &&
          RetTy->isRecordType() && isRegisterMode(RetTy) &&
          getContext().getTypeSize(RetTy) >= 16)
        FI.getReturnInfo() = ABIArgInfo::getDirect(llvm::IntegerType::get(
            getVMContext(), getContext().getTypeSize(RetTy)));
      else
        FI.getReturnInfo() = classifyReturnType(RetTy);
    }
    for (auto &I : FI.arguments())
      I.info = classifyArgumentType(I.type);
  }
};

class M68kTargetCodeGenInfo : public TargetCodeGenInfo {
public:
  M68kTargetCodeGenInfo(CodeGenTypes &CGT, bool IsNextStep)
      : TargetCodeGenInfo(IsNextStep
                              ? std::unique_ptr<ABIInfo>(
                                    std::make_unique<M68kABIInfo>(CGT))
                              : std::make_unique<DefaultABIInfo>(CGT)) {}
  void setTargetAttributes(const Decl *D, llvm::GlobalValue *GV,
                           CodeGen::CodeGenModule &M) const override;
};

} // namespace

void M68kTargetCodeGenInfo::setTargetAttributes(
    const Decl *D, llvm::GlobalValue *GV, CodeGen::CodeGenModule &M) const {
  if (const auto *FD = dyn_cast_or_null<FunctionDecl>(D)) {
    if (const auto *attr = FD->getAttr<M68kInterruptAttr>()) {
      // Handle 'interrupt' attribute:
      llvm::Function *F = cast<llvm::Function>(GV);

      // Step 1: Set ISR calling convention.
      F->setCallingConv(llvm::CallingConv::M68k_INTR);

      // Step 2: Add attributes goodness.
      F->addFnAttr(llvm::Attribute::NoInline);

      // Step 3: Emit ISR vector alias.
      unsigned Num = attr->getNumber() / 2;
      llvm::GlobalAlias::create(llvm::Function::ExternalLinkage,
                                "__isr_" + Twine(Num), F);
    }
  }
}

std::unique_ptr<TargetCodeGenInfo>
CodeGen::createM68kTargetCodeGenInfo(CodeGenModule &CGM) {
  return std::make_unique<M68kTargetCodeGenInfo>(
      CGM.getTypes(), CGM.getTarget().getTriple().isOSNextStep());
}
