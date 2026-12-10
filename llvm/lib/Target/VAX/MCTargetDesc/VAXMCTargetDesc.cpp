//===-- VAXMCTargetDesc.cpp - VAX Target Descriptions -----------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// This file provides VAX specific target descriptions.
//
//===----------------------------------------------------------------------===//

#include "VAXMCTargetDesc.h"
#include "VAXInstPrinter.h"
#include "VAXMCAsmInfo.h"
#include "TargetInfo/VAXTargetInfo.h"
#include "llvm/ADT/StringRef.h"
#include "llvm/MC/MCInst.h"
#include "llvm/MC/MCInstrAnalysis.h"
#include "llvm/MC/MCInstrInfo.h"
#include "llvm/MC/MCRegisterInfo.h"
#include "llvm/MC/MCStreamer.h"
#include "llvm/MC/MCSubtargetInfo.h"
#include "llvm/MC/TargetRegistry.h"
#include "llvm/Support/Compiler.h"
#include "llvm/Support/ErrorHandling.h"
#include "llvm/TargetParser/Triple.h"
#include <cstdint>
#include <string>

#define GET_INSTRINFO_MC_DESC
#define ENABLE_INSTR_PREDICATE_VERIFIER
#include "VAXGenInstrInfo.inc"

#define GET_SUBTARGETINFO_MC_DESC
#include "VAXGenSubtargetInfo.inc"

#define GET_REGINFO_MC_DESC
#include "VAXGenRegisterInfo.inc"

using namespace llvm;

static MCInstrInfo *createVAXMCInstrInfo() {
  MCInstrInfo *X = new MCInstrInfo();
  InitVAXMCInstrInfo(X);
  return X;
}

static MCRegisterInfo *createVAXMCRegisterInfo(const Triple & /*TT*/) {
  MCRegisterInfo *X = new MCRegisterInfo();
  InitVAXMCRegisterInfo(X, VAX::PC, 0, 0, VAX::PC);
  return X;
}

static MCSubtargetInfo *
createVAXMCSubtargetInfo(const Triple &TT, StringRef CPU, StringRef FS) {
  std::string CPUName = std::string(CPU);
  if (CPUName.empty())
    CPUName = "generic";

  return createVAXMCSubtargetInfoImpl(TT, CPUName, /*TuneCPU*/ CPUName, FS);
}

static MCStreamer *createMCStreamer(const Triple &T, MCContext &Context,
                                    std::unique_ptr<MCAsmBackend> &&MAB,
                                    std::unique_ptr<MCObjectWriter> &&OW,
                                    std::unique_ptr<MCCodeEmitter> &&Emitter) {
  if (!T.isOSBinFormatELF())
    llvm_unreachable("OS not supported");

  return createELFStreamer(Context, std::move(MAB), std::move(OW),
                           std::move(Emitter));
}

static MCInstPrinter *createVAXMCInstPrinter(const Triple & /*T*/,
                                               unsigned SyntaxVariant,
                                               const MCAsmInfo &MAI,
                                               const MCInstrInfo &MII,
                                               const MCRegisterInfo &MRI) {
  if (SyntaxVariant == 0)
    return new VAXInstPrinter(MAI, MII, MRI);
  return nullptr;
}

static MCRelocationInfo *createVAXElfRelocation(const Triple &TheTriple,
                                                  MCContext &Ctx) {
  return createMCRelocationInfo(TheTriple, Ctx);
}

namespace {

class VAXMCInstrAnalysis : public MCInstrAnalysis {
public:
  explicit VAXMCInstrAnalysis(const MCInstrInfo *Info)
      : MCInstrAnalysis(Info) {}

  bool evaluateBranch(const MCInst &Inst, uint64_t Addr, uint64_t Size,
                      uint64_t &Target) const override {
    if (!isConditionalBranch(Inst) && !isUnconditionalBranch(Inst) &&
        !isCall(Inst))
      return false;

    const MCInstrDesc &Desc = Info->get(Inst.getOpcode());
    for (unsigned I = 0; I != Desc.getNumOperands(); ++I) {
      if (Desc.operands()[I].OperandType != MCOI::OPERAND_PCREL)
        continue;
      if (I >= Inst.getNumOperands() || !Inst.getOperand(I).isImm())
        return false;
      Target = Addr + Size + Inst.getOperand(I).getImm();
      return true;
    }
    unsigned TargetIndex =
        Inst.getOpcode() == VAX::CALLS || Inst.getOpcode() == VAX::CALLG ? 1 : 0;
    if (TargetIndex >= Inst.getNumOperands() ||
        !Inst.getOperand(TargetIndex).isImm() ||
        Inst.getOperand(TargetIndex).getImm() == 0)
      return false;
    Target = Inst.getOperand(TargetIndex).getImm();
    return true;
  }
};

} // end anonymous namespace

static MCInstrAnalysis *createVAXInstrAnalysis(const MCInstrInfo *Info) {
  return new VAXMCInstrAnalysis(Info);
}

extern "C" LLVM_ABI LLVM_EXTERNAL_VISIBILITY void
LLVMInitializeVAXTargetMC() {
  // Register the MC asm info.
  RegisterMCAsmInfo<VAXMCAsmInfo> X(getTheVAXTarget());

  // Register the MC instruction info.
  TargetRegistry::RegisterMCInstrInfo(getTheVAXTarget(),
                                      createVAXMCInstrInfo);

  // Register the MC register info.
  TargetRegistry::RegisterMCRegInfo(getTheVAXTarget(),
                                    createVAXMCRegisterInfo);

  // Register the MC subtarget info.
  TargetRegistry::RegisterMCSubtargetInfo(getTheVAXTarget(),
                                          createVAXMCSubtargetInfo);

  // Register the MC code emitter
  TargetRegistry::RegisterMCCodeEmitter(getTheVAXTarget(),
                                        createVAXMCCodeEmitter);

  // Register the ASM Backend
  TargetRegistry::RegisterMCAsmBackend(getTheVAXTarget(),
                                       createVAXAsmBackend);

  // Register the MCInstPrinter.
  TargetRegistry::RegisterMCInstPrinter(getTheVAXTarget(),
                                        createVAXMCInstPrinter);

  // Register the ELF streamer.
  TargetRegistry::RegisterELFStreamer(getTheVAXTarget(), createMCStreamer);

  // Register the MC relocation info.
  TargetRegistry::RegisterMCRelocationInfo(getTheVAXTarget(),
                                           createVAXElfRelocation);

  // Register the MC instruction analyzer.
  TargetRegistry::RegisterMCInstrAnalysis(getTheVAXTarget(),
                                          createVAXInstrAnalysis);
}
