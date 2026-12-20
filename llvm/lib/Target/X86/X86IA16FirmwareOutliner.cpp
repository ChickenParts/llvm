//===- X86IA16FirmwareOutliner.cpp - Share IA16 firmware calls --------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "X86.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/ADT/STLExtras.h"
#include "llvm/IR/IRBuilder.h"
#include "llvm/IR/InstIterator.h"
#include "llvm/IR/IntrinsicsX86.h"
#include "llvm/IR/Module.h"
#include "llvm/InitializePasses.h"
#include "llvm/Pass.h"
#include <iterator>

using namespace llvm;

namespace {
class X86IA16FirmwareOutliner : public ModulePass {
public:
  static char ID;
  X86IA16FirmwareOutliner() : ModulePass(ID) {}
  StringRef getPassName() const override { return "IA16 firmware outlining"; }
  bool runOnModule(Module &M) override;
};

struct FrameCalls {
  Function *Caller;
  unsigned Vector, Variant, ImageAS;
  SmallVector<CallInst *, 4> Calls;

  bool matches(Function &F, unsigned V, unsigned Mode, unsigned AS) const {
    return Vector == V && Variant == Mode && ImageAS == AS &&
           Caller->getSection() == F.getSection() &&
           Caller->getAddressSpace() == F.getAddressSpace() &&
           Caller->getFnAttribute("target-cpu") == F.getFnAttribute("target-cpu") &&
           Caller->getFnAttribute("target-features") ==
               F.getFnAttribute("target-features");
  }
};
} // namespace

char X86IA16FirmwareOutliner::ID = 0;
INITIALIZE_PASS(X86IA16FirmwareOutliner, "x86-ia16-outline-firmware",
                "IA16 firmware outlining", false, false)

bool X86IA16FirmwareOutliner::runOnModule(Module &M) {
  SmallVector<FrameCalls, 8> Groups;
  for (Function &F : M) {
    if (F.isDeclaration() || !F.hasMinSize() || F.hasPersonalityFn() ||
        F.hasFnAttribute(Attribute::Naked) || F.hasFnAttribute("ia16-raw-entry") ||
        F.getCallingConv() == CallingConv::X86_INTR ||
        F.getCallingConv() == CallingConv::X86_IA16_InterruptService32 ||
        F.getCallingConv() == CallingConv::X86_IA16_FarCallback)
      continue;
    for (Instruction &I : instructions(F)) {
      auto *Call = dyn_cast<CallInst>(&I);
      if (!Call || Call->hasOperandBundles() || Call->isMustTailCall() ||
          Call->getIntrinsicID() != Intrinsic::x86_ia16_firmware_register_frame)
        continue;
      auto *Vector = dyn_cast<ConstantInt>(Call->getArgOperand(3));
      auto *Variant = dyn_cast<ConstantInt>(Call->getArgOperand(4));
      auto *ImageAS = dyn_cast<ConstantInt>(Call->getArgOperand(5));
      if (!Vector || !Variant || !ImageAS)
        continue;
      unsigned Mode = Variant->getZExtValue();
      // Share far calls (including saved-vector chains) and register-image
      // INT calls with pushed words. Distinct modes get separate helpers.
      if (!(Mode & (1 | 4)))
        continue;
      auto Group = llvm::find_if(Groups, [&](const FrameCalls &G) {
        return G.matches(F, Vector->getZExtValue(), Mode, ImageAS->getZExtValue());
      });
      if (Group == Groups.end()) {
        Groups.push_back({&F, unsigned(Vector->getZExtValue()), Mode,
                          unsigned(ImageAS->getZExtValue()), {}});
        Group = std::prev(Groups.end());
      }
      Group->Calls.push_back(Call);
    }
  }

  bool Changed = false;
  for (FrameCalls &G : Groups) {
    // A call plus the small helper frame is cheaper than two copies of the
    // firmware register trampoline. Single uses stay inline.
    if (G.Calls.size() < 2)
      continue;
    CallInst *First = G.Calls.front();
    LLVMContext &Ctx = M.getContext();
    SmallVector<unsigned, 3> Inputs = {0};
    if (G.ImageAS == 3 || (G.Variant & 16))
      Inputs.push_back(1);
    if ((G.Variant & 4) && (G.Variant & 8))
      Inputs.push_back(2);

    SmallVector<Type *, 3> Params;
    for (unsigned Index : Inputs)
      Params.push_back(First->getArgOperand(Index)->getType());
    Function *Helper = Function::Create(
        FunctionType::get(Type::getVoidTy(Ctx), Params, false),
        GlobalValue::InternalLinkage, G.Caller->getAddressSpace(),
        "__ia16_firmware_frame", &M);
    Helper->setCallingConv(CallingConv::Fast);
    if (G.Caller->hasSection())
      Helper->setSection(G.Caller->getSection());
    for (StringRef Name : {"target-cpu", "target-features"})
      if (Attribute Attr = G.Caller->getFnAttribute(Name); Attr.isValid())
        Helper->addFnAttr(Attr);
    Helper->addFnAttr(Attribute::NoInline);
    Helper->addFnAttr(Attribute::NoUnwind);
    Helper->addFnAttr(Attribute::MinSize);
    Helper->addFnAttr(Attribute::OptimizeForSize);

    IRBuilder<> B(BasicBlock::Create(Ctx, "entry", Helper));
    SmallVector<Value *, 6> Args;
    for (unsigned I = 0; I != 3; ++I)
      Args.push_back(ConstantInt::get(First->getArgOperand(I)->getType(), 0));
    auto Arg = Helper->arg_begin();
    for (unsigned Index : Inputs)
      Args[Index] = &*Arg++;
    for (unsigned I = 3; I != 6; ++I)
      Args.push_back(First->getArgOperand(I));
    B.CreateCall(First->getCalledFunction(), Args);
    B.CreateRetVoid();

    for (CallInst *Call : G.Calls) {
      B.SetInsertPoint(Call);
      B.SetCurrentDebugLocation(Call->getDebugLoc());
      SmallVector<Value *, 3> CallArgs;
      for (unsigned Index : Inputs)
        CallArgs.push_back(Call->getArgOperand(Index));
      B.CreateCall(Helper, CallArgs)->setCallingConv(CallingConv::Fast);
      Call->eraseFromParent();
    }
    Changed = true;
  }
  return Changed;
}

ModulePass *llvm::createX86IA16FirmwareOutlinerLegacyPass() {
  return new X86IA16FirmwareOutliner();
}
