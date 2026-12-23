//===-- VAXAsmPrinter.cpp - VAX LLVM assembly writer ------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
// Emits GNU-compatible VAX assembly: `.word <mask>` procedure entry mask
// followed by the function body using binutils VAX mnemonics.
//===----------------------------------------------------------------------===//

#include "VAXAsmPrinter.h"
#include "VAXInstrInfo.h"
#include "VAXMCInstLower.h"
#include "VAXMachineFunctionInfo.h"
#include "VAXTargetMachine.h"
#include "MCTargetDesc/VAXBaseInfo.h"
#include "MCTargetDesc/VAXInstPrinter.h"
#include "TargetInfo/VAXTargetInfo.h"
#include "llvm/CodeGen/AsmPrinter.h"
#include "llvm/CodeGen/MachineFrameInfo.h"
#include "llvm/CodeGen/MachineFunction.h"
#include "llvm/CodeGen/MachineInstr.h"
#include "llvm/CodeGen/MachinePassManager.h"
#include "llvm/CodeGen/TargetRegisterInfo.h"
#include "llvm/IR/Function.h"
#include "llvm/MC/MCContext.h"
#include "llvm/MC/MCExpr.h"
#include "llvm/MC/MCInst.h"
#include "llvm/MC/MCStreamer.h"
#include "llvm/MC/MCSymbol.h"
#include "llvm/MC/TargetRegistry.h"
#include "llvm/Support/Compiler.h"
#include "llvm/Support/raw_ostream.h"

#define DEBUG_TYPE "asm-printer"

using namespace llvm;

namespace {
class VAXAsmPrinter : public AsmPrinter {
public:
  explicit VAXAsmPrinter(TargetMachine &TM, std::unique_ptr<MCStreamer> S)
      : AsmPrinter(TM, std::move(S), ID) {}

  StringRef getPassName() const override { return "VAX Assembly Printer"; }

  void emitFunctionBodyStart() override;
  void emitInstruction(const MachineInstr *MI) override;
  bool PrintAsmOperand(const MachineInstr *MI, unsigned OpNo,
                       const char *ExtraCode, raw_ostream &O) override;
  bool PrintAsmMemoryOperand(const MachineInstr *MI, unsigned OpNo,
                             const char *ExtraCode, raw_ostream &O) override;

public:
  static char ID;
};
} // end of anonymous namespace

// Compute the CALLS entry mask: bit i set iff R<i> is callee-saved and used.
// GNU CALLS ABI preserves R6-R11 only (R0-R5 are scratch/args); the mask
// comes from the MachineRegisterInfo callee-saved list (actual used CSRs),
// mapped through the architectural register numbers via the register info.
static uint16_t computeEntryMask(const MachineFunction &MF) {
  const TargetRegisterInfo *TRI = MF.getSubtarget().getRegisterInfo();
  const MCPhysReg *CSRs = TRI->getCalleeSavedRegs(&MF);
  const MachineRegisterInfo &MRI = MF.getRegInfo();
  // Architectural VAX register numbers for the callee-saved range.
  static const unsigned ArchNum[12] = {0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11};
  static const MCPhysReg PhysForArch[12] = {
      VAX::R0, VAX::R1, VAX::R2, VAX::R3, VAX::R4, VAX::R5,
      VAX::R6, VAX::R7, VAX::R8, VAX::R9, VAX::R10, VAX::R11};
  uint16_t Mask = 0;
  if (!CSRs)
    return Mask;
  for (const MCPhysReg *P = CSRs; *P; ++P) {
    // Only consider registers actually used (live across the function);
    // entry mask must reflect saved regs, not the full CSR list.
    bool Used = false;
    for (unsigned A = 0; A < 12; ++A) {
      if (*P == PhysForArch[A]) {
        // Check liveness via callee-saved info: MRI tracks used physregs.
        Used = MRI.isPhysRegUsed(*P);
        if (Used)
          Mask |= (1u << ArchNum[A]);
        break;
      }
    }
    (void)Used;
  }
  // GNU ABI: only R6-R11 are callee-preserved; mask out R0-R5 even if the
  // generic CSR list names them.
  Mask &= 0x0FC0;
  return Mask;
}

void VAXAsmPrinter::emitFunctionBodyStart() {
  assert(MF && "AsmPrinter::MF must be set before emitting function body");
  uint16_t Mask = computeEntryMask(*MF);
  MF->getInfo<VAXMachineFunctionInfo>()->setEntryMask(Mask);
  OutStreamer->AddComment("VAX procedure entry mask");
  OutStreamer->emitIntValue(Mask, 2);
}

bool VAXAsmPrinter::PrintAsmOperand(const MachineInstr *MI, unsigned OpNo,
                                    const char *ExtraCode, raw_ostream &O) {
  // Let the generic printer handle modifiers such as %c and %n.
  if (ExtraCode && ExtraCode[0])
    return AsmPrinter::PrintAsmOperand(MI, OpNo, ExtraCode, O);

  const MachineOperand &MO = MI->getOperand(OpNo);
  if (MO.isReg()) {
    const TargetRegisterInfo *TRI = MF->getSubtarget().getRegisterInfo();
    O << '%' << StringRef(TRI->getRegAsmName(MO.getReg())).lower();
    return false;
  }
  if (MO.isImm()) {
    O << '$' << MO.getImm();
    return false;
  }
  if (MO.isGlobal()) {
    O << '$';
    PrintSymbolOperand(MO, O);
    return false;
  }

  return AsmPrinter::PrintAsmOperand(MI, OpNo, ExtraCode, O);
}

bool VAXAsmPrinter::PrintAsmMemoryOperand(const MachineInstr *MI,
                                          unsigned OpNo,
                                          const char *ExtraCode,
                                          raw_ostream &O) {
  if ((ExtraCode && ExtraCode[0]) || !MI->getOperand(OpNo).isReg())
    return true;
  O << '(';
  bool Failed = PrintAsmOperand(MI, OpNo, nullptr, O);
  O << ')';
  return Failed;
}

void VAXAsmPrinter::emitInstruction(const MachineInstr *MI) {
  VAXMCInstLower Lower(OutContext, *this);
  if (MI->getOpcode() == VAX::TLS_ADDR) {
    // The helper has no CALLS entry mask, and must be resolved inside this
    // image rather than through a CALLS-compatible PLT entry.
    MCSymbol *TP = OutContext.getOrCreateSymbol("__vax_read_tp");
    OutStreamer->emitSymbolAttribute(TP, MCSA_Hidden);
    MCSymbol *TLS = Lower.GetGlobalAddressSymbol(MI->getOperand(1));
    OutStreamer->emitSymbolAttribute(TLS, MCSA_ELF_TypeTLS);
    MCInst Call;
    Call.setOpcode(VAX::JSB);
    Call.addOperand(MCOperand::createExpr(MCSymbolRefExpr::create(TP, OutContext)));
    OutStreamer->emitInstruction(Call, getSubtargetInfo());

    MCInst Add;
    Add.setOpcode(VAX::ADDL3);
    Add.addOperand(MCOperand::createReg(MI->getOperand(0).getReg()));
    Add.addOperand(MCOperand::createReg(VAX::R0));
    Add.addOperand(Lower.LowerSymbolOperand(MI->getOperand(1), TLS));
    OutStreamer->emitInstruction(Add, getSubtargetInfo());
    return;
  }
  for (const MachineOperand &MO : MI->operands())
    if (MO.isGlobal() && MO.getTargetFlags() == VAXII::MO_TLSGD32)
      OutStreamer->emitSymbolAttribute(Lower.GetGlobalAddressSymbol(MO),
                                        MCSA_ELF_TypeTLS);
  MCInst Tmp;
  Lower.Lower(MI, Tmp);

  const unsigned Opcode = MI->getOpcode();
  const unsigned InvertedOpcode =
      VAXInstrInfo::getOppositeBranchOpcode(Opcode);
  const bool IsUnconditionalBranch = Opcode == VAX::BRB || Opcode == VAX::BRW;
  if ((IsUnconditionalBranch || InvertedOpcode != ~0u) &&
      MI->getNumOperands() && MI->getOperand(0).isMBB()) {
    // VAX conditional branches have only PC8 reach, BRW has only PC16 reach,
    // and inline assembly can make their eventual distance unknowable here.
    // Use a PC32 JMP for compiler MBB branches so emission is independent of
    // block-size estimates. The extra unconditional JMP is the deliberate
    // code-size cost of this correctness-first lowering.
    MCSymbol *Skip = nullptr;
    if (InvertedOpcode != ~0u) {
      Skip = OutContext.createTempSymbol();
      MCInst SkipBranch;
      SkipBranch.setOpcode(InvertedOpcode);
      SkipBranch.addOperand(MCOperand::createExpr(
          MCSymbolRefExpr::create(Skip, OutContext)));
      OutStreamer->emitInstruction(SkipBranch, getSubtargetInfo());
    }

    Tmp.setOpcode(VAX::JMP);
    OutStreamer->emitInstruction(Tmp, getSubtargetInfo());
    if (Skip)
      OutStreamer->emitLabel(Skip);
    return;
  }

  OutStreamer->emitInstruction(Tmp, getSubtargetInfo());
}

char VAXAsmPrinter::ID = 0;

INITIALIZE_PASS(VAXAsmPrinter, "vax-asm-printer", "VAX Assembly Printer",
                false, false)

extern "C" LLVM_ABI LLVM_EXTERNAL_VISIBILITY void
LLVMInitializeVAXAsmPrinter() {
  llvm::RegisterAsmPrinter<VAXAsmPrinter> X(getTheVAXTarget());
}
