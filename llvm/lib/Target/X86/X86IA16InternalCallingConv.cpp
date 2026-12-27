//===- X86IA16InternalCallingConv.cpp - IA16 private calls ----------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "X86.h"
#include "llvm/ADT/SmallPtrSet.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/IR/Attributes.h"
#include "llvm/IR/InlineAsm.h"
#include "llvm/IR/InstIterator.h"
#include "llvm/IR/Instructions.h"
#include "llvm/IR/Module.h"
#include "llvm/InitializePasses.h"
#include "llvm/Pass.h"
#include "llvm/Support/CommandLine.h"
#include "llvm/TargetParser/Triple.h"

using namespace llvm;

static cl::opt<bool> EnableIA16InternalCallingConv(
    "x86-ia16-internal-call-conv",
    cl::desc("Use narrower register clobbers for proven internal IA-16 "
             "calls"),
    cl::init(false), cl::Hidden);

static cl::opt<bool> EnableIA16InternalFast386CallingConv(
    "x86-ia16-internal-fast386-call-conv",
    cl::desc("Use the private 386 calling convention for proven internal "
             "IA-16 fastcc calls"),
    cl::init(true), cl::Hidden);

namespace {

class X86IA16InternalCallingConv final : public ModulePass {
public:
  static char ID;
  X86IA16InternalCallingConv() : ModulePass(ID) {}

  StringRef getPassName() const override {
    return "IA-16 internal calling convention promotion";
  }

  bool runOnModule(Module &M) override;
};

} // namespace

char X86IA16InternalCallingConv::ID = 0;

INITIALIZE_PASS(X86IA16InternalCallingConv, "x86-ia16-internal-calling-conv",
                "IA-16 internal calling convention promotion", false, false)

ModulePass *llvm::createX86IA16InternalCallingConvLegacyPass() {
  return new X86IA16InternalCallingConv();
}

static bool hasSupportedInternalCallingConv(CallingConv::ID CC) {
  return CC == CallingConv::Fast || CC == CallingConv::X86_WatCall;
}

static bool usesIA16DwordRegisters(const Function &F) {
  Attribute Features = F.getFnAttribute("target-features");
  if (!Features.isValid())
    return false;

  bool Has16BitMode = false;
  bool Has386 = false;
  StringRef FeatureList = Features.getValueAsString();
  while (!FeatureList.empty()) {
    auto [Feature, Rest] = FeatureList.split(',');
    if (Feature == "+16bit-mode")
      Has16BitMode = true;
    else if (Feature == "-16bit-mode")
      Has16BitMode = false;
    else if (Feature == "+isa-386")
      Has386 = true;
    else if (Feature == "-isa-386")
      Has386 = false;
    FeatureList = Rest;
  }
  return Has16BitMode && Has386;
}

static bool isSupportedInternalFast386Type(Type *Ty, const DataLayout &DL,
                                           bool IsReturn) {
  if (IsReturn && Ty->isVoidTy())
    return true;
  if (Ty->isPointerTy()) {
    unsigned PointerBits =
        DL.getPointerSizeInBits(Ty->getPointerAddressSpace());
    return PointerBits == 16 || PointerBits == 32;
  }
  return Ty->isIntegerTy() && Ty->getIntegerBitWidth() <= 64;
}

static bool hasSupportedInternalFast386Signature(const Function &F) {
  const DataLayout &DL = F.getParent()->getDataLayout();
  if (!isSupportedInternalFast386Type(F.getReturnType(), DL,
                                      /*IsReturn=*/true))
    return false;

  for (unsigned I = 0; I != F.arg_size(); ++I) {
    if (!isSupportedInternalFast386Type(F.getFunctionType()->getParamType(I),
                                        DL, /*IsReturn=*/false))
      return false;
    AttributeSet Attrs = F.getAttributes().getParamAttrs(I);
    if (Attrs.hasAttribute(Attribute::ByVal) ||
        Attrs.hasAttribute(Attribute::StructRet) ||
        Attrs.hasAttribute(Attribute::InAlloca) ||
        Attrs.hasAttribute(Attribute::Preallocated) ||
        Attrs.hasAttribute(Attribute::SwiftSelf) ||
        Attrs.hasAttribute(Attribute::SwiftError))
      return false;
  }
  return true;
}

static bool hasOnlyIA16DwordCallers(const Function &F) {
  const bool UsesSSNotDS = F.hasFnAttribute("ia16-ss-not-ds");
  for (const Use &U : F.uses()) {
    const auto *CB = cast<CallBase>(U.getUser());
    const Function *Caller = CB->getFunction();
    if (!usesIA16DwordRegisters(*Caller) ||
        Caller->hasFnAttribute("ia16-ss-not-ds") != UsesSSNotDS)
      return false;
  }
  return true;
}

static bool hasUnmodeledABIAttribute(const AttributeList &Attrs,
                                     bool AllowSSNotDS = false) {
  if (Attrs.hasFnAttr(Attribute::Naked) ||
      Attrs.hasFnAttr(Attribute::ReturnsTwice) ||
      Attrs.hasFnAttr("no_caller_saved_registers") ||
      Attrs.hasFnAttr("no_callee_saved_registers") ||
      Attrs.hasFnAttr("interrupt"))
    return true;

  for (Attribute A : Attrs.getFnAttrs()) {
    if (!A.isStringAttribute())
      continue;
    StringRef Name = A.getKindAsString();
    if (Name.starts_with("watcom_") ||
        (Name.starts_with("ia16-") &&
         !(AllowSSNotDS && Name == "ia16-ss-not-ds")))
      return true;
  }
  return false;
}

static bool isInterruptEntry(const Function &F) {
  Attribute RawEntryInterrupt = F.getFnAttribute("ia16-raw-entry-interrupt");
  switch (F.getCallingConv()) {
  case CallingConv::X86_INTR:
  case CallingConv::X86_IA16_FarCallback:
  case CallingConv::X86_IA16_InterruptService32:
    return true;
  default:
    return F.hasFnAttribute("interrupt") ||
           F.hasFnAttribute("ia16-far-callback") ||
           F.hasFnAttribute("ia16-interrupt-service32") ||
           (RawEntryInterrupt.isValid() &&
            RawEntryInterrupt.getValueAsString() != "0");
  }
}

static const Function *getDirectCallee(const CallBase &CB) {
  return dyn_cast<Function>(
      CB.getCalledOperand()->stripPointerCastsAndAliases());
}

static bool hasInlineAsmReference(const Function &F,
                                  ArrayRef<StringRef> AsmStrings);

static SmallPtrSet<const Function *, 16>
getInterruptReachableFunctions(Module &M, ArrayRef<StringRef> AsmStrings) {
  SmallPtrSet<const Function *, 16> Reachable;
  SmallVector<const Function *, 16> Worklist;
  for (const Function &F : M)
    if (isInterruptEntry(F) && Reachable.insert(&F).second)
      Worklist.push_back(&F);

  while (!Worklist.empty()) {
    const Function *Caller = Worklist.pop_back_val();
    bool HasUnknownCall = false;
    for (const Instruction &I : instructions(*Caller)) {
      const auto *CB = dyn_cast<CallBase>(&I);
      const Function *Callee = CB ? getDirectCallee(*CB) : nullptr;
      if (Callee && Callee->getParent() == &M &&
          Reachable.insert(Callee).second)
        Worklist.push_back(Callee);
      if (CB && (!Callee || CB->isInlineAsm()))
        HasUnknownCall = true;
    }

    // A reachable indirect call may target any local function whose address
    // escapes. Seed those functions, and any local symbol named by inline
    // assembly, then walk their direct callees on subsequent iterations.
    if (HasUnknownCall) {
      for (const Function &Target : M)
        if ((Target.hasAddressTaken() ||
             hasInlineAsmReference(Target, AsmStrings)) &&
            Reachable.insert(&Target).second)
          Worklist.push_back(&Target);
    }
  }
  return Reachable;
}

static bool hasInlineAsmReference(const Function &F,
                                  ArrayRef<StringRef> AsmStrings) {
  StringRef Name = F.getName();
  if (Name.starts_with("\1"))
    Name = Name.drop_front();
  if (Name.empty())
    return true;

  for (StringRef Asm : AsmStrings)
    if (Asm.contains(Name))
      return true;
  return false;
}

static bool hasOnlyMatchingDirectCalls(const Function &F,
                                       bool AllowSSNotDS = false,
                                       bool AllowValueAttributeMismatch =
                                           false) {
  if (F.use_empty())
    return false;

  for (const Use &U : F.uses()) {
    const auto *CB = dyn_cast<CallBase>(U.getUser());
    if (!CB || CB->getCalledOperand() != &F || CB->getCalledFunction() != &F ||
        CB->getFunctionType() != F.getFunctionType() ||
        CB->getCallingConv() != F.getCallingConv() || CB->isMustTailCall() ||
        hasUnmodeledABIAttribute(CB->getAttributes(), AllowSSNotDS) ||
        CB->arg_size() != F.arg_size())
      return false;

    if (AllowSSNotDS) {
      const bool UsesSSNotDS = F.hasFnAttribute("ia16-ss-not-ds");
      if (CB->getFunction()->hasFnAttribute("ia16-ss-not-ds") !=
              UsesSSNotDS ||
          (CB->hasFnAttr("ia16-ss-not-ds") && !UsesSSNotDS))
        return false;
    }

    if (!AllowValueAttributeMismatch) {
      if (CB->getAttributes().getRetAttrs() != F.getAttributes().getRetAttrs())
        return false;
      for (unsigned I = 0; I != F.arg_size(); ++I)
        if (CB->getAttributes().getParamAttrs(I) !=
            F.getAttributes().getParamAttrs(I))
          return false;
    } else {
      // Value attributes such as noundef and nonnull don't change this private
      // register layout. Only the attributes that affect argument placement or
      // extension must match on the Fast386 path.
      auto MatchingABIAttrs = [](AttributeSet A, AttributeSet B) {
        for (Attribute::AttrKind Kind :
             {Attribute::InReg, Attribute::SExt, Attribute::ZExt,
              Attribute::Nest, Attribute::ByVal, Attribute::StructRet,
              Attribute::InAlloca, Attribute::Preallocated,
              Attribute::SwiftSelf, Attribute::SwiftError})
          if (A.hasAttribute(Kind) != B.hasAttribute(Kind))
            return false;
        return true;
      };
      if (!MatchingABIAttrs(CB->getAttributes().getRetAttrs(),
                            F.getAttributes().getRetAttrs()))
        return false;
      for (unsigned I = 0; I != F.arg_size(); ++I)
        if (!MatchingABIAttrs(CB->getAttributes().getParamAttrs(I),
                              F.getAttributes().getParamAttrs(I)))
          return false;
    }
  }
  return true;
}

static bool hasInlineAsmCall(const Function &F) {
  for (const Instruction &I : instructions(F))
    if (const auto *CB = dyn_cast<CallBase>(&I); CB && CB->isInlineAsm())
      return true;
  return false;
}

static bool containsMustTailCall(const Function &F) {
  for (const Instruction &I : instructions(F))
    if (const auto *CB = dyn_cast<CallBase>(&I); CB && CB->isMustTailCall())
      return true;
  return false;
}

bool X86IA16InternalCallingConv::runOnModule(Module &M) {
  if ((!EnableIA16InternalCallingConv &&
       !EnableIA16InternalFast386CallingConv) ||
      Triple(M.getTargetTriple()).getArch() != Triple::ia16)
    return false;

  SmallVector<StringRef, 8> AsmStrings;
  for (const Module::GlobalAsmFragment &Frag : M.getModuleInlineAsm())
    AsmStrings.push_back(Frag.Asm);
  for (Function &F : M)
    for (Instruction &I : instructions(F))
      if (auto *CB = dyn_cast<CallBase>(&I); CB && CB->isInlineAsm())
        AsmStrings.push_back(
            cast<InlineAsm>(CB->getCalledOperand())->getAsmString());

  SmallPtrSet<const Function *, 16> InterruptReachable =
      getInterruptReachableFunctions(M, AsmStrings);
  SmallVector<Function *, 16> Candidates;
  for (Function &F : M) {
    if (!hasSupportedInternalCallingConv(F.getCallingConv()) ||
        F.isDeclaration() || !F.hasLocalLinkage() || F.isVarArg() ||
        F.hasAddressTaken() || InterruptReachable.contains(&F) ||
        containsMustTailCall(F) || hasInlineAsmCall(F) ||
        hasInlineAsmReference(F, AsmStrings))
      continue;

    const bool Fast386Candidate =
        EnableIA16InternalFast386CallingConv &&
        F.getCallingConv() == CallingConv::Fast &&
        usesIA16DwordRegisters(F) && hasOnlyIA16DwordCallers(F) &&
        hasSupportedInternalFast386Signature(F) &&
        !hasUnmodeledABIAttribute(F.getAttributes(),
                                  /*AllowSSNotDS=*/true) &&
        hasOnlyMatchingDirectCalls(F, /*AllowSSNotDS=*/true,
                                   /*AllowValueAttributeMismatch=*/true);
    const bool LegacyCandidate =
        EnableIA16InternalCallingConv &&
        !hasUnmodeledABIAttribute(F.getAttributes()) &&
        hasOnlyMatchingDirectCalls(F);
    if (!Fast386Candidate && !LegacyCandidate)
      continue;
    Candidates.push_back(&F);
  }

  bool Changed = false;
  for (Function *F : Candidates) {
    // An IA-16 FastCC edge can use the native i386 register and stack layout
    // only if every caller and the callee require 386-class instructions. A
    // single 8086 caller keeps the entire local function on the old word ABI.
    if (EnableIA16InternalFast386CallingConv &&
        F->getCallingConv() == CallingConv::Fast &&
        usesIA16DwordRegisters(*F) && hasOnlyIA16DwordCallers(*F) &&
        hasSupportedInternalFast386Signature(*F)) {
      F->setCallingConv(CallingConv::X86_IA16_InternalFast386);
      for (Use &U : F->uses())
        cast<CallBase>(U.getUser())
            ->setCallingConv(CallingConv::X86_IA16_InternalFast386);
      Changed = true;
      continue;
    }

    if (!EnableIA16InternalCallingConv ||
        F->hasFnAttribute("ia16-ss-not-ds") ||
        hasUnmodeledABIAttribute(F->getAttributes()) ||
        !hasOnlyMatchingDirectCalls(*F))
      continue;

    F->addFnAttr("x86-ia16-internal-call");
    for (Use &U : F->uses())
      cast<CallBase>(U.getUser())
          ->addFnAttr(Attribute::get(M.getContext(), "x86-ia16-internal-call"));
    Changed = true;
  }
  return Changed;
}
