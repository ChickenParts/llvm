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
    cl::desc("Use the private IA-16 calling convention for proven internal "
             "calls"),
    cl::init(false), cl::Hidden);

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

static bool hasUnmodeledABIAttribute(const AttributeList &Attrs) {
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
    if (Name.starts_with("watcom_") || Name.starts_with("ia16-"))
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

static bool hasOnlyMatchingDirectCalls(const Function &F) {
  if (F.use_empty())
    return false;

  for (const Use &U : F.uses()) {
    const auto *CB = dyn_cast<CallBase>(U.getUser());
    if (!CB || CB->getCalledOperand() != &F || CB->getCalledFunction() != &F ||
        CB->getFunctionType() != F.getFunctionType() ||
        CB->getCallingConv() != F.getCallingConv() || CB->isMustTailCall() ||
        hasUnmodeledABIAttribute(CB->getAttributes()) ||
        CB->arg_size() != F.arg_size() ||
        CB->getAttributes().getRetAttrs() != F.getAttributes().getRetAttrs())
      return false;
    for (unsigned I = 0; I != F.arg_size(); ++I)
      if (CB->getAttributes().getParamAttrs(I) !=
          F.getAttributes().getParamAttrs(I))
        return false;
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
  if (!EnableIA16InternalCallingConv ||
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
        hasUnmodeledABIAttribute(F.getAttributes()) ||
        hasInlineAsmReference(F, AsmStrings) || !hasOnlyMatchingDirectCalls(F))
      continue;
    Candidates.push_back(&F);
  }

  for (Function *F : Candidates) {
    F->addFnAttr("x86-ia16-internal-call");
    for (Use &U : F->uses())
      cast<CallBase>(U.getUser())
          ->addFnAttr(Attribute::get(M.getContext(), "x86-ia16-internal-call"));
  }
  return !Candidates.empty();
}
