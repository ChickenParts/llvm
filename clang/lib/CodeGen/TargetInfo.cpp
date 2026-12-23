//===---- TargetInfo.cpp - Encapsulate target details -----------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// These classes wrap the information about a call or function
// definition used to handle ABI compliancy.
//
//===----------------------------------------------------------------------===//

#include "TargetInfo.h"
#include "ABIInfo.h"
#include "ABIInfoImpl.h"
#include "CodeGenFunction.h"
#include "clang/AST/Decl.h"
#include "clang/AST/Expr.h"
#include "clang/AST/GlobalDecl.h"
#include "clang/Basic/CodeGenOptions.h"
#include "clang/CodeGen/CGFunctionInfo.h"
#include "llvm/ADT/StringExtras.h"
#include "llvm/ADT/Twine.h"
#include "llvm/IR/Function.h"
#include "llvm/IR/Metadata.h"
#include "llvm/IR/Type.h"
#include "llvm/Support/raw_ostream.h"

using namespace clang;
using namespace CodeGen;

LLVM_DUMP_METHOD void ABIArgInfo::dump() const {
  raw_ostream &OS = llvm::errs();
  OS << "(ABIArgInfo Kind=";
  switch (TheKind) {
  case Direct:
    OS << "Direct Type=";
    if (llvm::Type *Ty = getCoerceToType())
      Ty->print(OS);
    else
      OS << "null";
    break;
  case Extend:
    OS << "Extend";
    break;
  case Ignore:
    OS << "Ignore";
    break;
  case InAlloca:
    OS << "InAlloca Offset=" << getInAllocaFieldIndex();
    break;
  case Indirect:
    OS << "Indirect Align=" << getIndirectAlign().getQuantity()
       << " ByVal=" << getIndirectByVal()
       << " Realign=" << getIndirectRealign();
    break;
  case IndirectAliased:
    OS << "Indirect Align=" << getIndirectAlign().getQuantity()
       << " AadrSpace=" << getIndirectAddrSpace()
       << " Realign=" << getIndirectRealign();
    break;
  case Expand:
    OS << "Expand";
    break;
  case CoerceAndExpand:
    OS << "CoerceAndExpand Type=";
    getCoerceAndExpandType()->print(OS);
    break;
  case TargetSpecific:
    OS << "TargetSpecific Type=";
    if (llvm::Type *Ty = getCoerceToType())
      Ty->print(OS);
    else
      OS << "null";
    break;
  }
  OS << ")\n";
}

TargetCodeGenInfo::TargetCodeGenInfo(std::unique_ptr<ABIInfo> Info)
    : Info(std::move(Info)) {}

TargetCodeGenInfo::~TargetCodeGenInfo() = default;

// If someone can figure out a general rule for this, that would be great.
// It's probably just doomed to be platform-dependent, though.
unsigned TargetCodeGenInfo::getSizeOfUnwindException() const {
  if (getABIInfo().getCodeGenOpts().hasSEHExceptions())
    return getABIInfo().getDataLayout().getPointerSizeInBits() > 32 ? 64 : 48;
  // Verified for:
  //   x86-64     FreeBSD, Linux, Darwin
  //   x86-32     FreeBSD, Linux, Darwin
  //   PowerPC    Linux
  //   ARM        Darwin (*not* EABI)
  //   AArch64    Linux
  return 32;
}

bool TargetCodeGenInfo::isNoProtoCallVariadic(const CallArgList &args,
                                     const FunctionNoProtoType *fnType) const {
  // The following conventions are known to require this to be false:
  //   x86_stdcall
  //   MIPS
  // For everything else, we just prefer false unless we opt out.
  return false;
}

void
TargetCodeGenInfo::getDependentLibraryOption(llvm::StringRef Lib,
                                             llvm::SmallString<24> &Opt) const {
  // This assumes the user is passing a library name like "rt" instead of a
  // filename like "librt.a/so", and that they don't care whether it's static or
  // dynamic.
  Opt = "-l";
  Opt += Lib;
}

unsigned TargetCodeGenInfo::getDeviceKernelCallingConv() const {
  // Device kernels are called via an explicit runtime API with arguments,
  // such as set with clSetKernelArg() for OpenCL, not as normal
  // sub-functions.  This uses a modified version of the C calling convention
  // which simplifies the treatment of non-scalar types.  (The rule adjustment
  // hapens in CodeGenTypes::arrangeLLVMFunctionInfo.)
  //
  // Outside of OpenCL, kernels currently do not exist for CPU targets.
  assert(getABIInfo().getContext().getLangOpts().OpenCL &&
         "Kernel calling convention only defined for OpenCL");
  return llvm::CallingConv::C;
}

void TargetCodeGenInfo::setOCLKernelStubCallingConvention(
    const FunctionType *&FT) const {
  FT = getABIInfo().getContext().adjustFunctionType(
      FT, FT->getExtInfo().withCallingConv(CC_C));
}

llvm::Constant *TargetCodeGenInfo::getNullPointer(const CodeGen::CodeGenModule &CGM,
    llvm::PointerType *T, QualType QT) const {
  return llvm::ConstantPointerNull::get(T);
}

LangAS TargetCodeGenInfo::getGlobalVarAddressSpace(CodeGenModule &CGM,
                                                   const VarDecl *D) const {
  assert(!CGM.getLangOpts().OpenCL &&
         !(CGM.getLangOpts().CUDA && CGM.getLangOpts().CUDAIsDevice) &&
         "Address space agnostic languages only");
  return D ? D->getType().getAddressSpace() : LangAS::Default;
}

StringRef
TargetCodeGenInfo::getLLVMSyncScopeStr(const LangOptions &LangOpts,
                                       SyncScope Scope,
                                       llvm::AtomicOrdering Ordering) const {
  return ""; /* default sync scope */
}

llvm::SyncScope::ID
TargetCodeGenInfo::getLLVMSyncScopeID(const LangOptions &LangOpts,
                                      SyncScope Scope,
                                      llvm::AtomicOrdering Ordering,
                                      llvm::LLVMContext &Ctx) const {
  return Ctx.getOrInsertSyncScopeID(
      getLLVMSyncScopeStr(LangOpts, Scope, Ordering));
}

void CodeGen::addAtomicIgnoreDenormalModeMetadata(CodeGenFunction &CGF,
                                                  llvm::Instruction &AtomicInst,
                                                  bool AllowHalf) {
  auto *RMW = dyn_cast<llvm::AtomicRMWInst>(&AtomicInst);
  if (!RMW || RMW->getOperation() != llvm::AtomicRMWInst::FAdd)
    return;

  llvm::Type *Ty = RMW->getType();
  if (!Ty->isFloatTy() && !(AllowHalf && Ty->isHalfTy()))
    return;

  RMW->setMetadata(llvm::LLVMContext::MD_atomic_ignore_denormal_mode,
                   llvm::MDNode::get(CGF.getLLVMContext(), {}));
}

void TargetCodeGenInfo::addStackProbeTargetAttributes(
    const Decl *D, llvm::GlobalValue *GV, CodeGen::CodeGenModule &CGM) const {
  if (llvm::Function *Fn = dyn_cast_or_null<llvm::Function>(GV)) {
    if (CGM.getCodeGenOpts().StackProbeSize != 4096)
      Fn->addFnAttr("stack-probe-size",
                    llvm::utostr(CGM.getCodeGenOpts().StackProbeSize));
    if (CGM.getCodeGenOpts().NoStackArgProbe)
      Fn->addFnAttr("no-stack-arg-probe");
  }
}

/// Create an OpenCL kernel for an enqueued block.
///
/// The kernel has the same function type as the block invoke function. Its
/// name is the name of the block invoke function postfixed with "_kernel".
/// It simply calls the block invoke function then returns.
llvm::Value *TargetCodeGenInfo::createEnqueuedBlockKernel(
    CodeGenFunction &CGF, llvm::Function *Invoke, llvm::Type *BlockTy) const {
  auto *InvokeFT = Invoke->getFunctionType();
  auto &C = CGF.getLLVMContext();
  std::string Name = Invoke->getName().str() + "_kernel";
  auto *FT = llvm::FunctionType::get(llvm::Type::getVoidTy(C),
                                     InvokeFT->params(), false);
  auto *F = llvm::Function::Create(FT, llvm::GlobalValue::ExternalLinkage, Name,
                                   &CGF.CGM.getModule());
  llvm::CallingConv::ID KernelCC =
      CGF.getTypes().ClangCallConvToLLVMCallConv(CallingConv::CC_DeviceKernel);
  F->setCallingConv(KernelCC);

  llvm::AttrBuilder KernelAttrs(C);

  // FIXME: This is missing setTargetAttributes
  CGF.CGM.addDefaultFunctionDefinitionAttributes(KernelAttrs);
  F->addFnAttrs(KernelAttrs);

  if (CGF.Builder.getIsFPConstrained())
    F->addFnAttr(llvm::Attribute::StrictFP);

  auto IP = CGF.Builder.saveIP();
  auto *BB = llvm::BasicBlock::Create(C, "entry", F);
  auto &Builder = CGF.Builder;
  Builder.SetInsertPoint(BB);
  llvm::SmallVector<llvm::Value *, 2> Args(llvm::make_pointer_range(F->args()));
  llvm::CallInst *Call = Builder.CreateCall(Invoke, Args);
  Call->setCallingConv(Invoke->getCallingConv());

  Builder.CreateRetVoid();
  Builder.restoreIP(IP);
  return F;
}

void TargetCodeGenInfo::setBranchProtectionFnAttributes(
    const TargetInfo::BranchProtectionInfo &BPI, llvm::Function &F) {
  // Called on already created and initialized function where attributes already
  // set from command line attributes but some might need to be removed as the
  // actual BPI is different.

  if (BPI.SignReturnAddr != LangOptions::SignReturnAddressScopeKind::None) {
    F.addFnAttr("sign-return-address", BPI.getSignReturnAddrStr());
    F.addFnAttr("sign-return-address-key", BPI.getSignKeyStr());
  } else {
    if (F.hasFnAttribute("sign-return-address"))
      F.removeFnAttr("sign-return-address");
    if (F.hasFnAttribute("sign-return-address-key"))
      F.removeFnAttr("sign-return-address-key");
  }

  if (BPI.SignReturnAddressHardening ==
      LangOptions::SignReturnAddressHardeningKind::None) {
    F.removeFnAttr("sign-return-address-harden");
  } else {
    F.addFnAttr("sign-return-address-harden",
                BPI.getSignReturnAddressHardeningStr());
  }

  auto AddRemoveAttributeAsSet = [&](bool Set, const StringRef &ModAttr) {
    if (Set)
      F.addFnAttr(ModAttr);
    else if (F.hasFnAttribute(ModAttr))
      F.removeFnAttr(ModAttr);
  };

  AddRemoveAttributeAsSet(BPI.BranchTargetEnforcement,
                          "branch-target-enforcement");
  AddRemoveAttributeAsSet(BPI.BranchProtectionPAuthLR,
                          "branch-protection-pauth-lr");
  AddRemoveAttributeAsSet(BPI.GuardedControlStack, "guarded-control-stack");
}

void TargetCodeGenInfo::initBranchProtectionFnAttributes(
    const TargetInfo::BranchProtectionInfo &BPI, llvm::AttrBuilder &FuncAttrs) {
  // Only used for initializing attributes in the AttrBuilder, which will not
  // contain any of these attributes so no need to remove anything.
  if (BPI.SignReturnAddr != LangOptions::SignReturnAddressScopeKind::None) {
    FuncAttrs.addAttribute("sign-return-address", BPI.getSignReturnAddrStr());
    FuncAttrs.addAttribute("sign-return-address-key", BPI.getSignKeyStr());
  }
  if (BPI.SignReturnAddressHardening !=
      LangOptions::SignReturnAddressHardeningKind::None)
    FuncAttrs.addAttribute("sign-return-address-harden",
                           BPI.getSignReturnAddressHardeningStr());
  if (BPI.BranchTargetEnforcement)
    FuncAttrs.addAttribute("branch-target-enforcement");
  if (BPI.BranchProtectionPAuthLR)
    FuncAttrs.addAttribute("branch-protection-pauth-lr");
  if (BPI.GuardedControlStack)
    FuncAttrs.addAttribute("guarded-control-stack");
}

void TargetCodeGenInfo::setPointerAuthFnAttributes(
    const PointerAuthOptions &Opts, llvm::Function &F) {
  auto UpdateAttr = [&F](bool AttrShouldExist, StringRef AttrName) {
    if (AttrShouldExist && !F.hasFnAttribute(AttrName))
      F.addFnAttr(AttrName);
    if (!AttrShouldExist && F.hasFnAttribute(AttrName))
      F.removeFnAttr(AttrName);
  };
  UpdateAttr(Opts.ReturnAddresses, "ptrauth-returns");
  UpdateAttr((bool)Opts.FunctionPointers, "ptrauth-calls");
  UpdateAttr(Opts.AuthTraps, "ptrauth-auth-traps");
  UpdateAttr(Opts.IndirectGotos, "ptrauth-indirect-gotos");
  UpdateAttr(Opts.AArch64JumpTableHardening, "aarch64-jump-table-hardening");
}

void TargetCodeGenInfo::initPointerAuthFnAttributes(
    const PointerAuthOptions &Opts, llvm::AttrBuilder &FuncAttrs) {
  if (Opts.ReturnAddresses)
    FuncAttrs.addAttribute("ptrauth-returns");
  if (Opts.FunctionPointers)
    FuncAttrs.addAttribute("ptrauth-calls");
  if (Opts.AuthTraps)
    FuncAttrs.addAttribute("ptrauth-auth-traps");
  if (Opts.IndirectGotos)
    FuncAttrs.addAttribute("ptrauth-indirect-gotos");
  if (Opts.AArch64JumpTableHardening)
    FuncAttrs.addAttribute("aarch64-jump-table-hardening");
}

namespace {

static std::string getIA16RawEntryOperandName(CodeGenModule &CGM,
                                              const Expr *Expression) {
  const Expr *E = Expression ? Expression->IgnoreParenImpCasts() : nullptr;
  if (const auto *DRE = dyn_cast_or_null<DeclRefExpr>(E)) {
    if (const auto *VD = dyn_cast<VarDecl>(DRE->getDecl()))
      return CGM.getMangledName(GlobalDecl(VD)).str();
  }

  Expr::EvalResult Result;
  if (E && E->EvaluateAsInt(Result, CGM.getContext()))
    return llvm::utostr(Result.Val.getInt().getZExtValue());
  return {};
}

class DefaultTargetCodeGenInfo : public TargetCodeGenInfo {
public:
  DefaultTargetCodeGenInfo(CodeGen::CodeGenTypes &CGT)
      : TargetCodeGenInfo(std::make_unique<DefaultABIInfo>(CGT)) {}

  void setTargetAttributes(const Decl *D, llvm::GlobalValue *GV,
                           CodeGenModule &CGM) const override {
    if (CGM.getTarget().getTriple().getArch() != llvm::Triple::ia16)
      return;
    const auto *FD = dyn_cast_or_null<FunctionDecl>(D);
    if (!FD)
      return;
    auto *Fn = cast<llvm::Function>(GV);

    if (const auto *Raw = FD->getAttr<IA16RawEntryAttr>()) {
      Fn->addFnAttr("ia16-raw-entry");
      Fn->addFnAttr("ia16-raw-entry-stack-end",
                    getIA16RawEntryOperandName(CGM, Raw->getStackEnd()));
      Fn->addFnAttr("ia16-raw-entry-stack-segment",
                    getIA16RawEntryOperandName(CGM, Raw->getStackSegment()));
      Fn->addFnAttr("ia16-raw-entry-data-segment",
                    getIA16RawEntryOperandName(CGM, Raw->getDataSegment()));
      Fn->addFnAttr("ia16-raw-entry-direction",
                    getIA16RawEntryOperandName(CGM, Raw->getDirectionPolicy()));
      Fn->addFnAttr("ia16-raw-entry-interrupt",
                    getIA16RawEntryOperandName(CGM, Raw->getInterruptPolicy()));
      Fn->addFnAttr("ia16-raw-entry-snapshot",
                    getIA16RawEntryOperandName(CGM, Raw->getSnapshotPolicy()));
      if (const Expr *Scratch = Raw->getSnapshotScratch())
        Fn->addFnAttr("ia16-raw-entry-snapshot-scratch",
                      getIA16RawEntryOperandName(CGM, Scratch));
      Fn->addFnAttr("disable-tail-calls", "true");
      return;
    }

    if (const auto *IRQ = FD->getAttr<IA16IRQTableAttr>()) {
      if (CGM.getCodeGenOpts().NumRegisterParameters)
        CGM.Error(FD->getLocation(), "IA16 IRQ tables do not support -mregparm");
      const auto *Handler = cast<FunctionDecl>(
          cast<DeclRefExpr>(IRQ->getHandler()->IgnoreParenImpCasts())->getDecl());
      auto *Body = cast<llvm::Function>(
          CGM.GetAddrOfFunction(GlobalDecl(Handler))->stripPointerCasts());
      CGM.addUsedGlobal(Body, /*ReferencedFromTargetCode=*/true);
      Body->addFnAttr(llvm::Attribute::NoIPA);
      Fn->addFnAttr("ia16-irq-table-count", llvm::utostr(IRQ->getCount()));
      Fn->setMetadata("ia16.irq.handler",
                      llvm::MDNode::get(CGM.getLLVMContext(),
                                        llvm::ValueAsMetadata::get(Body)));
      if (const Expr *DS = IRQ->getDataSegment())
        Fn->addFnAttr("ia16-irq-table-data", getIA16RawEntryOperandName(CGM, DS));
      Fn->addFnAttr(llvm::Attribute::NoIPA);
      return;
    }

    if (const auto *Entry = FD->getAttr<IA16DispatchedFarEntryAttr>()) {
      if (CGM.getCodeGenOpts().NumRegisterParameters)
        CGM.Error(FD->getLocation(),
                  "IA16 dispatched far entry does not support -mregparm");
      auto RetainedSymbol = [&](const Expr *Operand) -> StringRef {
        const auto *Ref = cast<DeclRefExpr>(Operand->IgnoreParenImpCasts());
        const ValueDecl *Decl = Ref->getDecl();
        llvm::Constant *Address;
        if (const auto *Handler = dyn_cast<FunctionDecl>(Decl))
          Address = CGM.GetAddrOfFunction(GlobalDecl(Handler));
        else
          Address = CGM.GetAddrOfGlobalVar(cast<VarDecl>(Decl));
        auto *Symbol = cast<llvm::GlobalValue>(Address->stripPointerCasts());
        CGM.addUsedGlobal(Symbol, /*ReferencedFromTargetCode=*/true);
        return Symbol->getName();
      };

      Fn->addFnAttr("ia16-dispatched-far-entry");
      Fn->addFnAttr("ia16-dispatched-far-control",
                    RetainedSymbol(Entry->getControl()));
      Fn->addFnAttr("ia16-dispatched-far-stack-top",
                    getIA16RawEntryOperandName(CGM, Entry->getStackTop()));
      Fn->addFnAttr("ia16-dispatched-far-stack-stride",
                    llvm::utostr(Entry->getStride()));
      Fn->addFnAttr("ia16-dispatched-far-legacy",
                    RetainedSymbol(Entry->getLegacy()));
      Fn->addFnAttr("ia16-dispatched-far-wide",
                    RetainedSymbol(Entry->getWide()));
      if (Entry->getOverflowCode())
        Fn->addFnAttr(
            "ia16-dispatched-far-overflow-code",
            getIA16RawEntryOperandName(CGM, Entry->getOverflowCode()));
      Fn->addFnAttr(llvm::Attribute::NoIPA);
      return;
    }

    const Expr *FarEntryStackTop = nullptr;
    bool TransparentFarEntry = false;
    if (const auto *FarEntry = FD->getAttr<IA16FarEntry32Attr>())
      FarEntryStackTop = FarEntry->getStackTop();
    else if (const auto *FarEntry =
                 FD->getAttr<IA16FarEntry32TransparentAttr>()) {
      FarEntryStackTop = FarEntry->getStackTop();
      TransparentFarEntry = true;
    }
    if (FarEntryStackTop) {
      Fn->addFnAttr("ia16-far-entry32-stack-top",
                    getIA16RawEntryOperandName(CGM, FarEntryStackTop));
      if (TransparentFarEntry)
        Fn->addFnAttr("ia16-far-entry32-transparent");
      Fn->addFnAttr("disable-tail-calls", "true");
      Fn->addFnAttr(llvm::Attribute::NoInline);
      Fn->addFnAttr(llvm::Attribute::NoIPA);
      return;
    }

    if (const auto *FarJump = FD->getAttr<IA16FarJumpEntry32Attr>()) {
      Fn->addFnAttr("ia16-far-jump-entry32");
      Fn->addFnAttr("ia16-far-jump-entry32-stack-top",
                    getIA16RawEntryOperandName(CGM, FarJump->getStackTop()));
      Fn->addFnAttr(
          "ia16-far-jump-entry32-data-segment",
          getIA16RawEntryOperandName(CGM, FarJump->getDataSegment()));
      Fn->addFnAttr(
          "ia16-far-jump-entry32-stack-segment",
          getIA16RawEntryOperandName(CGM, FarJump->getStackSegment()));
      Fn->addFnAttr("disable-tail-calls", "true");
      Fn->addFnAttr(llvm::Attribute::NoInline);
      Fn->addFnAttr(llvm::Attribute::NoIPA);
      return;
    }

    if (FD->hasAttr<AnyX86InterruptAttr>()) {
      Fn->setCallingConv(llvm::CallingConv::X86_INTR);
      if (const auto *Private = FD->getAttr<IA16PrivateStackAttr>()) {
        Fn->addFnAttr("ia16-private-stack");
        Fn->addFnAttr("ia16-private-stack-bottom",
                      getIA16RawEntryOperandName(CGM, Private->getStackBottom()));
        Fn->addFnAttr("ia16-private-stack-top",
                      getIA16RawEntryOperandName(CGM, Private->getStackTop()));
        Fn->addFnAttr("ia16-private-stack-scratch",
                      getIA16RawEntryOperandName(CGM, Private->getScratch()));
        if (const Expr *Segment = Private->getSegment())
          Fn->addFnAttr("ia16-private-stack-segment",
                        getIA16RawEntryOperandName(CGM, Segment));
        Fn->addFnAttr("disable-tail-calls", "true");
      }
      if (const auto *LoadDS = FD->getAttr<IA16LoadDSAttr>()) {
        Fn->addFnAttr("ia16-loadds");
        if (const Expr *Segment = LoadDS->getSegment())
          Fn->addFnAttr("ia16-loadds-segment",
                        getIA16RawEntryOperandName(CGM, Segment));
      }
      // The incoming pointer denotes the real hardware frame. Do not mark it
      // byval: optimizers may discard writes to an ordinary by-value copy, but
      // edits to interrupt FLAGS must remain visible on IRET.
      QualType Frame = FD->getParamDecl(0)->getType()->getPointeeType();
      Fn->addParamAttr(
          0, llvm::Attribute::getWithByRefType(
                 Fn->getContext(), CGM.getTypes().ConvertType(Frame)));
      return;
    }

    const auto *FT = FD->getType()->getAs<FunctionType>();
    if (FT && FT->getCallConv() == CC_IA16InterruptService32) {
      Fn->setCallingConv(llvm::CallingConv::X86_IA16_InterruptService32);
      Fn->addFnAttr("ia16-interrupt-service32");
      // DeadArgumentElimination must not shrink this stack ABI when the
      // helper is static and an architectural context pointer is unused by
      // its C body. Entry lowering reads all three original argument slots.
      Fn->addFnAttr(llvm::Attribute::NoIPA);
      Fn->addFnAttr(llvm::Attribute::NoInline);
      Fn->addFnAttr("disable-tail-calls", "true");
      return;
    }

    if (FT && FT->getCallConv() == CC_IA16FarCallback) {
      Fn->setCallingConv(llvm::CallingConv::X86_IA16_FarCallback);
      Fn->addFnAttr("ia16-far-callback");
      if (const auto *Private = FD->getAttr<IA16PrivateStackAttr>()) {
        Fn->addFnAttr("ia16-private-stack");
        Fn->addFnAttr("ia16-private-stack-bottom",
                      getIA16RawEntryOperandName(CGM, Private->getStackBottom()));
        Fn->addFnAttr("ia16-private-stack-top",
                      getIA16RawEntryOperandName(CGM, Private->getStackTop()));
        Fn->addFnAttr("ia16-private-stack-scratch",
                      getIA16RawEntryOperandName(CGM, Private->getScratch()));
        if (const Expr *Segment = Private->getSegment())
          Fn->addFnAttr("ia16-private-stack-segment",
                        getIA16RawEntryOperandName(CGM, Segment));
        Fn->addFnAttr("disable-tail-calls", "true");
      }
      if (const auto *LoadDS = FD->getAttr<IA16LoadDSAttr>()) {
        Fn->addFnAttr("ia16-loadds");
        if (const Expr *Segment = LoadDS->getSegment())
          Fn->addFnAttr("ia16-loadds-segment",
                        getIA16RawEntryOperandName(CGM, Segment));
      }
    }
    if (const auto *Contract = FD->getAttr<WatcomParmRegsAttr>()) {
      if (Contract->getRegisters().split('|').first.contains("+ds")) {
        if (const auto *LoadDS = FD->getAttr<IA16LoadDSAttr>()) {
          Fn->addFnAttr("ia16-loadds");
          if (const Expr *Segment = LoadDS->getSegment())
            Fn->addFnAttr("ia16-loadds-segment",
                          getIA16RawEntryOperandName(CGM, Segment));
        }
      }
    }
  }
};
} // namespace

std::unique_ptr<TargetCodeGenInfo>
CodeGen::createDefaultTargetCodeGenInfo(CodeGenModule &CGM) {
  return std::make_unique<DefaultTargetCodeGenInfo>(CGM.getTypes());
}
