//===-- M68kAsmPrinter.cpp - M68k LLVM Assembly Printer ---------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
///
/// \file
/// This file contains a printer that converts from our internal representation
/// of machine-dependent LLVM code to GAS-format M68k assembly language.
///
//===----------------------------------------------------------------------===//

// TODO Conform to Motorola ASM syntax

#include "M68kAsmPrinter.h"

#include "M68k.h"
#include "M68kMachineFunction.h"
#include "M68kSubtarget.h"
#include "MCTargetDesc/M68kBaseInfo.h"
#include "MCTargetDesc/M68kInstPrinter.h"
#include "MCTargetDesc/M68kMCAsmInfo.h"
#include "TargetInfo/M68kTargetInfo.h"

#include "llvm/CodeGen/AsmPrinterAnalysis.h"
#include "llvm/MC/TargetRegistry.h"
#include "llvm/MC/MCContext.h"
#include "llvm/MC/MCExpr.h"

using namespace llvm;

#define DEBUG_TYPE "m68k-asm-printer"

static int farBranchCondition(unsigned Opcode) {
  switch (Opcode) {
  default:
    return -1;
  case M68k::BRA8:
    return 0;
  case M68k::Bhi8:
    return 3;
  case M68k::Bls8:
    return 2;
  case M68k::Bcc8:
    return 5;
  case M68k::Bcs8:
    return 4;
  case M68k::Bne8:
    return 7;
  case M68k::Beq8:
    return 6;
  case M68k::Bvc8:
    return 9;
  case M68k::Bvs8:
    return 8;
  case M68k::Bpl8:
    return 11;
  case M68k::Bmi8:
    return 10;
  case M68k::Bge8:
    return 13;
  case M68k::Blt8:
    return 12;
  case M68k::Bgt8:
    return 15;
  case M68k::Ble8:
    return 14;
  }
}

static unsigned inverseBranchOpcode(unsigned Cond) {
  switch (Cond) {
  default:
    llvm_unreachable("invalid M68k branch condition");
  case 2:
    return M68k::Bhi8;
  case 3:
    return M68k::Bls8;
  case 4:
    return M68k::Bcc8;
  case 5:
    return M68k::Bcs8;
  case 6:
    return M68k::Bne8;
  case 7:
    return M68k::Beq8;
  case 8:
    return M68k::Bvc8;
  case 9:
    return M68k::Bvs8;
  case 10:
    return M68k::Bpl8;
  case 11:
    return M68k::Bmi8;
  case 12:
    return M68k::Bge8;
  case 13:
    return M68k::Blt8;
  case 14:
    return M68k::Bgt8;
  case 15:
    return M68k::Ble8;
  }
}

// The veneer temporarily moves SP by eight bytes. Check the actual emitted
// CFA rule at this instruction, including epilogue remember/restore rows;
// merely having a frame pointer does not establish that rule everywhere.
static bool hasStableVeneerCFA(const MachineFunction &MF,
                               const MachineInstr &Branch) {
  if (!MF.needsFrameMoves())
    return true;
  // Each basic-block section can have a separate FDE with its own initial
  // state, so linear function-wide CFI is insufficient to prove this case.
  if (MF.hasBBSections())
    return false;
  // The target's CIE starts with an SP-based register-plus-offset CFA.
  int CFAReg =
      MF.getSubtarget().getRegisterInfo()->getDwarfRegNum(M68k::SP, true);
  const int FrameReg =
      MF.getSubtarget().getRegisterInfo()->getDwarfRegNum(M68k::A6, true);
  SmallVector<int, 4> Saved;
  for (const MachineBasicBlock &MBB : MF) {
    bool EpilogueRemember = false;
    for (const MachineInstr &MI : MBB) {
      if (&MI == &Branch)
        return CFAReg == FrameReg;
      if (MI.isCFIInstruction()) {
        const auto &CFI =
            MF.getFrameInstructions()[MI.getOperand(0).getCFIIndex()];
        switch (CFI.getOperation()) {
        case MCCFIInstruction::OpDefCfa:
          CFAReg = CFI.getRegister();
          break;
        case MCCFIInstruction::OpDefCfaRegister:
          // A register-only update does not turn an unknown CFA expression
          // into a proven register-plus-offset rule.
          if (CFAReg >= 0)
            CFAReg = CFI.getRegister();
          break;
        case MCCFIInstruction::OpRememberState:
          Saved.push_back(CFAReg);
          EpilogueRemember |= MI.getFlag(MachineInstr::FrameDestroy);
          break;
        case MCCFIInstruction::OpRestoreState:
          CFAReg = Saved.empty() ? -1 : Saved.pop_back_val();
          break;
        case MCCFIInstruction::OpEscape:
        case MCCFIInstruction::OpLLVMDefAspaceCfa:
          CFAReg = -1;
          break;
        default:
          break;
        }
      } else if (MI.isInlineAsm() ||
                 (MI.getFlag(MachineInstr::FrameDestroy) &&
                  MI.modifiesRegister(M68k::A6,
                                      MF.getSubtarget().getRegisterInfo()))) {
        CFAReg = -1;
      }
      if (MI.isReturn() && EpilogueRemember) {
        CFAReg = Saved.empty() ? -1 : Saved.pop_back_val();
        EpilogueRemember = false;
      }
    }
  }
  return false;
}

// Prove that A6 still holds the address established by the ordinary LINK
// prologue. This permits a temporary CFA rule around a veneer even when
// inline assembly has changed the current CFI rule. A return ends an
// epilogue in layout; subsequent blocks are reached with their entry frame.
static bool hasPhysicalVeneerFrame(const MachineFunction &MF,
                                   const MachineInstr &Branch) {
  if (MF.hasBBSections() ||
      MF.getInfo<M68kMachineFunctionInfo>()->getTCReturnAddrDelta() != 0)
    return false;
  const TargetRegisterInfo *TRI = MF.getSubtarget().getRegisterInfo();
  // A layout-order scan alone cannot rule out a back edge from a block that
  // changes A6. Require a single entry prologue and forbid other A6 writes
  // except in return-block epilogues, regardless of their layout position.
  unsigned Links = 0;
  for (const MachineBasicBlock &MBB : MF) {
    bool Returns = llvm::any_of(MBB, [](const MachineInstr &MI) {
      return MI.isReturn();
    });
    for (const MachineInstr &MI : MBB) {
      if (&MBB == &MF.front() && !Links && MI.isTerminator())
        return false;
      bool Link = MI.getOpcode() == M68k::LINK16 &&
                  MI.getFlag(MachineInstr::FrameSetup) &&
                  MI.getOperand(0).isReg() &&
                  TRI->regsOverlap(MI.getOperand(0).getReg(), M68k::A6);
      if (Link) {
        if (&MBB != &MF.front() || ++Links != 1)
          return false;
      } else if (MI.modifiesRegister(M68k::A6, TRI) &&
                 !(MI.getFlag(MachineInstr::FrameDestroy) && Returns &&
                   MBB.succ_empty())) {
        return false;
      }
    }
  }
  if (Links != 1)
    return false;
  bool Established = false;
  for (const MachineBasicBlock &MBB : MF) {
    bool Epilogue = false, BeforeEpilogue = false;
    for (const MachineInstr &MI : MBB) {
      if (&MI == &Branch)
        return Established;
      if (!Epilogue && MI.getFlag(MachineInstr::FrameDestroy)) {
        Epilogue = true;
        BeforeEpilogue = Established;
      }
      if (MI.getOpcode() == M68k::LINK16 &&
          MI.getFlag(MachineInstr::FrameSetup) && MI.getOperand(0).isReg() &&
          TRI->regsOverlap(MI.getOperand(0).getReg(), M68k::A6))
        Established = true;
      else if (MI.modifiesRegister(M68k::A6, TRI))
        Established = false;
      if (MI.isReturn() && Epilogue)
        Established = BeforeEpilogue;
    }
  }
  return false;
}

bool M68kAsmPrinter::runOnMachineFunction(MachineFunction &MF) {
  MMFI = MF.getInfo<M68kMachineFunctionInfo>();
  MCInstLowering = std::make_unique<M68kMCInstLower>(MF, *this);
  AsmPrinter::runOnMachineFunction(MF);
  return true;
}

void M68kAsmPrinter::printOperand(const MachineInstr *MI, int OpNum,
                                  raw_ostream &OS) {
  const MachineOperand &MO = MI->getOperand(OpNum);
  switch (MO.getType()) {
  case MachineOperand::MO_Register: {
    Register Reg = MO.getReg();
    if (Reg.isValid())
      OS << "%" << M68kInstPrinter::getRegisterName(Reg);
    break;
  }
  case MachineOperand::MO_Immediate:
    OS << '#' << MO.getImm();
    break;
  case MachineOperand::MO_MachineBasicBlock:
    MO.getMBB()->getSymbol()->print(OS, MAI);
    break;
  case MachineOperand::MO_GlobalAddress:
    PrintSymbolOperand(MO, OS);
    break;
  case MachineOperand::MO_BlockAddress:
    GetBlockAddressSymbol(MO.getBlockAddress())->print(OS, MAI);
    break;
  case MachineOperand::MO_ConstantPoolIndex: {
    const DataLayout &DL = getDataLayout();
    OS << DL.getInternalSymbolPrefix() << "CPI" << getFunctionNumber() << '_'
       << MO.getIndex();
    break;
  }
  default:
    llvm_unreachable("not implemented");
  }
}

bool M68kAsmPrinter::PrintAsmOperand(const MachineInstr *MI, unsigned OpNo,
                                     const char *ExtraCode, raw_ostream &OS) {
  // Print the operand if there is no operand modifier.
  if (!ExtraCode || !ExtraCode[0]) {
    printOperand(MI, OpNo, OS);
    return false;
  }

  // Fallback to the default implementation.
  return AsmPrinter::PrintAsmOperand(MI, OpNo, ExtraCode, OS);
}

void M68kAsmPrinter::printDisp(const MachineInstr *MI, unsigned opNum,
                               raw_ostream &O) {
  // Print immediate displacement without the '#' predix
  const MachineOperand &Op = MI->getOperand(opNum);
  if (Op.isImm()) {
    O << Op.getImm();
    return;
  }
  // Displacement is relocatable, so we're pretty permissive about what
  // can be put here.
  printOperand(MI, opNum, O);
}

void M68kAsmPrinter::printScale(const MachineInstr *MI, unsigned opNum,
                                raw_ostream &O) {
  const MachineOperand &Op = MI->getOperand(opNum);
  // Scale has to be an immediate.
  unsigned Scale = Op.getImm();
  // We only print it out when it's larger than 1
  if (Scale > 1)
    O << "*" << Scale;
}

void M68kAsmPrinter::printAbsMem(const MachineInstr *MI, unsigned OpNum,
                                 raw_ostream &O) {
  const MachineOperand &MO = MI->getOperand(OpNum);
  if (MO.isImm())
    O << format("$%0" PRIx64, (uint64_t)MO.getImm());
  else
    PrintAsmMemoryOperand(MI, OpNum, nullptr, O);
}

bool M68kAsmPrinter::PrintAsmMemoryOperand(const MachineInstr *MI,
                                           unsigned OpNo, const char *ExtraCode,
                                           raw_ostream &OS) {
  const MachineOperand &MO = MI->getOperand(OpNo);
  switch (MO.getType()) {
  case MachineOperand::MO_Immediate:
    // Immediate value that goes here is the addressing mode kind we set
    // in M68kDAGToDAGISel::SelectInlineAsmMemoryOperand.
    using namespace M68k;
    // Skip the addressing mode kind operand.
    ++OpNo;
    // Decode MemAddrModeKind.
    switch (static_cast<MemAddrModeKind>(MO.getImm())) {
    case MemAddrModeKind::j:
      printARIMem(MI, OpNo, OS);
      break;
    case MemAddrModeKind::o:
      printARIPIMem(MI, OpNo, OS);
      break;
    case MemAddrModeKind::e:
      printARIPDMem(MI, OpNo, OS);
      break;
    case MemAddrModeKind::p:
      printARIDMem(MI, OpNo, OS);
      break;
    case MemAddrModeKind::f:
    case MemAddrModeKind::F:
      printARIIMem(MI, OpNo, OS);
      break;
    case MemAddrModeKind::k:
      printPCIMem(MI, 0, OpNo, OS);
      break;
    case MemAddrModeKind::q:
      printPCDMem(MI, 0, OpNo, OS);
      break;
    case MemAddrModeKind::b:
      printAbsMem(MI, OpNo, OS);
      break;
    default:
      llvm_unreachable("Unrecognized memory addressing mode");
    }
    return false;
  case MachineOperand::MO_GlobalAddress:
    PrintSymbolOperand(MO, OS);
    return false;
  case MachineOperand::MO_BlockAddress:
    GetBlockAddressSymbol(MO.getBlockAddress())->print(OS, MAI);
    return false;
  case MachineOperand::MO_Register:
    // This is a special case where it is treated as a memory reference, with
    // the register holding the address value. Thus, we print it as ARI here.
    if (M68kII::isAddressRegister(MO.getReg())) {
      printARIMem(MI, OpNo, OS);
      return false;
    }
    break;
  default:
    break;
  }
  return AsmPrinter::PrintAsmMemoryOperand(MI, OpNo, ExtraCode, OS);
}

void M68kAsmPrinter::emitInstruction(const MachineInstr *MI) {
  M68k_MC::verifyInstructionPredicates(MI->getOpcode(),
                                       getSubtargetInfo().getFeatureBits());

  switch (MI->getOpcode()) {
  case M68k::GETGOT32: {
    unsigned Reg = MI->getOperand(0).getReg();
    MCInst Lea;
    Lea.setOpcode(M68k::LEA32q);
    Lea.addOperand(MCOperand::createReg(Reg));
    Lea.addOperand(MCOperand::createImm(0));
    OutStreamer->emitInstruction(Lea, getSubtargetInfo());

    const MCExpr *GOT = MCSymbolRefExpr::create(
        OutContext.getOrCreateSymbol("_GLOBAL_OFFSET_TABLE_"),
        M68k::S_GOTPCREL, OutContext);
    GOT = MCBinaryExpr::createAdd(GOT, MCConstantExpr::create(4, OutContext),
                                  OutContext);
    MCInst Add;
    Add.setOpcode(M68k::ADD32ai);
    Add.addOperand(MCOperand::createReg(Reg));
    Add.addOperand(MCOperand::createReg(Reg));
    Add.addOperand(MCOperand::createExpr(GOT));
    OutStreamer->emitInstruction(Add, getSubtargetInfo());
    return;
  }
  default: {
    if (MI->isPseudo()) {
      LLVM_DEBUG(dbgs() << "Pseudo opcode(" << MI->getOpcode()
                        << ") found in EmitInstruction()\n");
      llvm_unreachable("Cannot proceed");
    }
    break;
  }
  case M68k::TAILJMPj:
  case M68k::TAILJMPq:
    // Lower these as normal, but add some comments.
    OutStreamer->AddComment("TAILCALL");
    break;
  }

  MCInst TmpInst0;
  MCInstLowering->Lower(MI, TmpInst0);
  int Cond = farBranchCondition(MI->getOpcode());
  const auto &ST = MF->getSubtarget<M68kSubtarget>();
  bool TemporaryCFA = false;
  if (Cond >= 0 && MI->getOperand(0).isMBB() && ST.isTargetELF() &&
      !ST.atLeastM68020() && TM.getCodeModel() == CodeModel::Large &&
      ST.isPositionIndependent() &&
      !MF->getFunction().hasFnAttribute(Attribute::Naked) &&
      (hasStableVeneerCFA(*MF, *MI) ||
       (TemporaryCFA = hasPhysicalVeneerFrame(*MF, *MI)))) {
    if (TemporaryCFA) {
      OutStreamer->emitCFIRememberState({});
      OutStreamer->emitCFIDefCfa(
          MF->getSubtarget().getRegisterInfo()->getDwarfRegNum(M68k::A6, true),
          8, {});
    }
    if (!OutStreamer->hasRawTextSupport()) {
      // This extra operand is an internal marker. Only compiler-created
      // branches in ordinary functions may acquire the stack-using veneer.
      TmpInst0.addOperand(MCOperand::createImm(M68k::FarBranchRelaxMarker));
    } else {
      // Text assembly cannot carry the internal MC marker. Emit a conservative
      // veneer with a local label so reassembly retains full reach.
      auto Emit = [&](unsigned Opcode, std::initializer_list<MCOperand> Ops) {
        MCInst Inst;
        Inst.setOpcode(Opcode);
        for (const MCOperand &Op : Ops)
          Inst.addOperand(Op);
        OutStreamer->emitInstruction(Inst, getSubtargetInfo());
      };
      auto Reg = [](unsigned R) { return MCOperand::createReg(R); };
      auto Imm = [](int64_t V) { return MCOperand::createImm(V); };
      MCSymbol *Skip = OutContext.createTempSymbol();
      if (Cond) {
        Emit(
            inverseBranchOpcode(Cond),
            {MCOperand::createExpr(MCSymbolRefExpr::create(Skip, OutContext))});
      }
      Emit(M68k::SUBQ32a, {Reg(M68k::SP), Imm(4), Reg(M68k::SP)});
      Emit(M68k::MOVM32em, {Reg(M68k::SP), Imm(256)});
      MCSymbol *PC = OutContext.createTempSymbol();
      OutStreamer->emitLabel(PC);
      Emit(M68k::LEA32q, {Reg(M68k::A0), Imm(0)});
      const MCExpr *Disp = MCBinaryExpr::createSub(
          TmpInst0.getOperand(0).getExpr(),
          MCSymbolRefExpr::create(PC, OutContext), OutContext);
      Disp = MCBinaryExpr::createSub(
          Disp, MCConstantExpr::create(2, OutContext), OutContext);
      Emit(M68k::ADD32ai,
           {Reg(M68k::A0), Reg(M68k::A0), MCOperand::createExpr(Disp)});
      Emit(M68k::MOVM32pm, {Imm(4), Reg(M68k::SP), Imm(256)});
      Emit(M68k::MOVM32mo, {Imm(256), Reg(M68k::SP)});
      Emit(M68k::RTS, {});
      if (Cond)
        OutStreamer->emitLabel(Skip);
      if (TemporaryCFA)
        OutStreamer->emitCFIRestoreState({});
      return;
    }
  }
  OutStreamer->emitInstruction(TmpInst0, getSubtargetInfo());
  if (TemporaryCFA)
    OutStreamer->emitCFIRestoreState({});
  if (MI->isReturn() && getFunctionCFISectionType(*MF) != CFISection::None) {
    // MachineVerifier does not allow a CFI instruction after a terminator.
    // Close an epilogue's remembered state here, at the address after return,
    // so subsequent blocks in layout start with the pre-epilogue frame.
    for (const MachineInstr &I : *MI->getParent()) {
      if (!I.isCFIInstruction() || !I.getFlag(MachineInstr::FrameDestroy))
        continue;
      const auto &CFI =
          MF->getFrameInstructions()[I.getOperand(0).getCFIIndex()];
      if (CFI.getOperation() == MCCFIInstruction::OpRememberState) {
        OutStreamer->emitCFIRestoreState({});
        break;
      }
    }
  }
}

void M68kAsmPrinter::emitFunctionBodyStart() {}

void M68kAsmPrinter::emitFunctionBodyEnd() {}

void M68kAsmPrinter::emitEndOfAsmFile(Module &M) {}

char M68kAsmPrinter::ID = 0;

INITIALIZE_PASS(M68kAsmPrinter, "m68k-asm-printer", "M68k Assembly Printer",
                false, false)

extern "C" LLVM_EXTERNAL_VISIBILITY void LLVMInitializeM68kAsmPrinter() {
  RegisterAsmPrinter<M68kAsmPrinter> X(getTheM68kTarget());
}

PreservedAnalyses M68kAsmPrinterBeginPass::run(Module &M,
                                               ModuleAnalysisManager &MAM) {
  M68kAsmPrinter &AsmPrinter = static_cast<M68kAsmPrinter &>(
      MAM.getResult<AsmPrinterAnalysis>(M).getPrinter());
  setupModuleAsmPrinter(M, MAM, AsmPrinter);
  AsmPrinter.doInitialization(M);
  return PreservedAnalyses::all();
}

PreservedAnalyses
M68kAsmPrinterPass::run(MachineFunction &MF,
                        MachineFunctionAnalysisManager &MFAM) {
  M68kAsmPrinter &AsmPrinter = static_cast<M68kAsmPrinter &>(
      MFAM.getResult<ModuleAnalysisManagerMachineFunctionProxy>(MF)
          .getCachedResult<AsmPrinterAnalysis>(*MF.getFunction().getParent())
          ->getPrinter());
  setupMachineFunctionAsmPrinter(MFAM, MF, AsmPrinter);
  AsmPrinter.runOnMachineFunction(MF);
  return PreservedAnalyses::all();
}

PreservedAnalyses M68kAsmPrinterEndPass::run(Module &M,
                                             ModuleAnalysisManager &MAM) {
  M68kAsmPrinter &AsmPrinter = static_cast<M68kAsmPrinter &>(
      MAM.getResult<AsmPrinterAnalysis>(M).getPrinter());
  setupModuleAsmPrinter(M, MAM, AsmPrinter);
  AsmPrinter.doFinalization(M);
  return PreservedAnalyses::all();
}
