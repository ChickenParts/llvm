//=-- VAXMCInstLower.cpp - Convert VAX MachineInstr to an MCInst --------=//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// This file contains code to lower VAX MachineInstrs to their corresponding
// MCInst records.
//
//===----------------------------------------------------------------------===//

#include "VAXMCInstLower.h"
#include "VAXInstrInfo.h"

#include "MCTargetDesc/VAXBaseInfo.h"
#include "MCTargetDesc/VAXMCAsmInfo.h"
#include "MCTargetDesc/VAXMCExpr.h"
#include "llvm/ADT/SmallString.h"
#include "llvm/CodeGen/AsmPrinter.h"
#include "llvm/CodeGen/MachineBasicBlock.h"
#include "llvm/CodeGen/MachineInstr.h"
#include "llvm/MC/MCAsmInfo.h"
#include "llvm/MC/MCContext.h"
#include "llvm/MC/MCExpr.h"
#include "llvm/MC/MCInst.h"
#include "llvm/Support/ErrorHandling.h"
#include "llvm/Support/raw_ostream.h"

using namespace llvm;

MCSymbol *
VAXMCInstLower::GetGlobalAddressSymbol(const MachineOperand &MO) const {
  return Printer.getSymbol(MO.getGlobal());
}

MCSymbol *
VAXMCInstLower::GetBlockAddressSymbol(const MachineOperand &MO) const {
  return Printer.GetBlockAddressSymbol(MO.getBlockAddress());
}

MCSymbol *
VAXMCInstLower::GetExternalSymbolSymbol(const MachineOperand &MO) const {
  return Printer.GetExternalSymbolSymbol(MO.getSymbolName());
}

MCSymbol *VAXMCInstLower::GetJumpTableSymbol(const MachineOperand &MO) const {
  SmallString<256> Name;
  raw_svector_ostream(Name)
      << Printer.MAI.getInternalSymbolPrefix() << "JTI"
      << Printer.getFunctionNumber() << '_' << MO.getIndex();
  // Create a symbol for the name.
  return Ctx.getOrCreateSymbol(Name.str());
}

MCSymbol *
VAXMCInstLower::GetConstantPoolIndexSymbol(const MachineOperand &MO) const {
  SmallString<256> Name;
  raw_svector_ostream(Name)
      << Printer.MAI.getInternalSymbolPrefix() << "CPI"
      << Printer.getFunctionNumber() << '_' << MO.getIndex();
  // Create a symbol for the name.
  return Ctx.getOrCreateSymbol(Name.str());
}

MCOperand VAXMCInstLower::LowerSymbolOperand(const MachineOperand &MO,
                                             MCSymbol *Sym) const {
  const MCExpr *Expr = MCSymbolRefExpr::create(Sym, Ctx);
  if (!MO.isJTI() && MO.getOffset())
    Expr = MCBinaryExpr::createAdd(
        Expr, MCConstantExpr::create(MO.getOffset(), Ctx), Ctx);
  if (MO.getTargetFlags() == VAXII::MO_GOT32)
    Expr = VAXMCExpr::createExpr(Expr, VAXMCExpr::Kind::GOT32, 0, Ctx);
  else if (MO.getTargetFlags() == VAXII::MO_PLT32)
    Expr = VAXMCExpr::createExpr(Expr, VAXMCExpr::Kind::PLT32, 0, Ctx);
  else if (MO.getTargetFlags() == VAXII::MO_GOTTPREL32)
    Expr = VAXMCExpr::createExpr(Expr, VAXMCExpr::Kind::GOTTPREL32, 0, Ctx);
  else if (MO.getTargetFlags() == VAXII::MO_TLSGD32)
    Expr = VAXMCExpr::createExpr(Expr, VAXMCExpr::Kind::TLSGD32, 0, Ctx);
  else if (MO.getTargetFlags() == VAXII::MO_TPREL32)
    Expr = VAXMCExpr::createExpr(
        VAXMCExpr::createExpr(Expr, VAXMCExpr::Kind::TPREL32, 0, Ctx),
        VAXMCExpr::Kind::Immediate, 0, Ctx);
  return MCOperand::createExpr(Expr);
}

void VAXMCInstLower::Lower(const MachineInstr *MI, MCInst &OutMI) const {
  unsigned Opc = MI->getOpcode();
  unsigned MemoryOpcode = 0;
  switch (Opc) {
  case VAX::RELOAD32: MemoryOpcode = VAX::INSVrr; break;
  case VAX::SPILL32: MemoryOpcode = VAX::INSVmr; break;
  case VAX::LOAD32: MemoryOpcode = VAX::MOVLrm; break;
  case VAX::STORE32: MemoryOpcode = VAX::MOVLmr; break;
  case VAX::LEA32: MemoryOpcode = VAX::MOVAB; break;
  case VAX::LOAD8S: MemoryOpcode = VAX::CVTBL; break;
  case VAX::LOAD8Z: MemoryOpcode = VAX::MOVZBL; break;
  case VAX::LOAD16S: MemoryOpcode = VAX::CVTWL; break;
  case VAX::LOAD16Z: MemoryOpcode = VAX::MOVZWL; break;
  case VAX::STORE8: MemoryOpcode = VAX::MOVBmr; break;
  case VAX::STORE16: MemoryOpcode = VAX::MOVWmr; break;
  default: break;
  }
  if (MemoryOpcode) {
    OutMI.setOpcode(MemoryOpcode);
    OutMI.addOperand(MCOperand::createReg(MI->getOperand(0).getReg()));
    const MachineOperand &BaseMO = MI->getOperand(1);
    const MCExpr *Expr;
    if (BaseMO.isReg()) {
      Expr = VAXMCExpr::createRegisterExpr(
          MI->getOperand(2).getImm(),
          getVAXRegisterNumbering(BaseMO.getReg()),
          VAXMCExpr::Kind::RegisterDisplacement, Ctx);
    } else {
      MCSymbol *Symbol;
      switch (BaseMO.getType()) {
      case MachineOperand::MO_GlobalAddress:
        Symbol = GetGlobalAddressSymbol(BaseMO);
        break;
      case MachineOperand::MO_BlockAddress:
        Symbol = GetBlockAddressSymbol(BaseMO);
        break;
      case MachineOperand::MO_ConstantPoolIndex:
        Symbol = GetConstantPoolIndexSymbol(BaseMO);
        break;
      case MachineOperand::MO_JumpTableIndex:
        Symbol = GetJumpTableSymbol(BaseMO);
        break;
      case MachineOperand::MO_ExternalSymbol:
        Symbol = GetExternalSymbolSymbol(BaseMO);
        break;
      default:
        llvm_unreachable("unsupported VAX memory base");
      }
      Expr = LowerSymbolOperand(BaseMO, Symbol).getExpr();
      if (MI->getOperand(2).getImm())
        Expr = MCBinaryExpr::createAdd(
            MCConstantExpr::create(MI->getOperand(2).getImm(), Ctx), Expr,
            Ctx);
    }
    if (Opc == VAX::SPILL32) {
      OutMI.addOperand(MCOperand::createImm(0));
      OutMI.addOperand(MCOperand::createImm(32));
    }
    OutMI.addOperand(MCOperand::createExpr(Expr));
    if (Opc == VAX::RELOAD32) {
      OutMI.addOperand(MCOperand::createImm(0));
      OutMI.addOperand(MCOperand::createImm(32));
    }
    return;
  }
  if (Opc == VAX::ALLOCSTACK) {
    OutMI.setOpcode(VAX::SUBL2ri);
    OutMI.addOperand(MCOperand::createReg(VAX::SP));
    OutMI.addOperand(MCOperand::createReg(VAX::SP));
    OutMI.addOperand(MCOperand::createImm(MI->getOperand(0).getImm()));
    return;
  }
  OutMI.setOpcode(Opc);

  for (const MachineOperand &MO : MI->operands()) {
    MCOperand MCOp;
    switch (MO.getType()) {
    case MachineOperand::MO_Register:
      if ((Opc == VAX::CALLS && &MO == &MI->getOperand(1)) ||
          (Opc == VAX::JMP && &MO == &MI->getOperand(0))) {
        // A computed control-transfer target uses register-deferred mode.
        MCOp = MCOperand::createExpr(VAXMCExpr::createRegisterExpr(
            0, getVAXRegisterNumbering(MO.getReg()),
            VAXMCExpr::Kind::RegisterIndirect, Ctx));
        break;
      }
      // Ignore all implicit register operands.
      if (MO.isImplicit())
        continue;
      MCOp = MCOperand::createReg(MO.getReg());
      break;
    case MachineOperand::MO_Immediate:
      MCOp = MCOperand::createImm(MO.getImm());
      break;
    case MachineOperand::MO_MachineBasicBlock:
      MCOp = MCOperand::createExpr(
          MCSymbolRefExpr::create(MO.getMBB()->getSymbol(), Ctx));
      break;
    case MachineOperand::MO_RegisterMask:
      continue;
    case MachineOperand::MO_GlobalAddress:
      MCOp = LowerSymbolOperand(MO, GetGlobalAddressSymbol(MO));
      break;
    case MachineOperand::MO_BlockAddress:
      MCOp = LowerSymbolOperand(MO, GetBlockAddressSymbol(MO));
      break;
    case MachineOperand::MO_ExternalSymbol:
      MCOp = LowerSymbolOperand(MO, GetExternalSymbolSymbol(MO));
      break;
    case MachineOperand::MO_JumpTableIndex:
      MCOp = LowerSymbolOperand(MO, GetJumpTableSymbol(MO));
      break;
    case MachineOperand::MO_ConstantPoolIndex:
      MCOp = LowerSymbolOperand(MO, GetConstantPoolIndexSymbol(MO));
      break;
    default:
      MI->print(errs());
      llvm_unreachable("unknown operand type");
    }

    OutMI.addOperand(MCOp);
  }
}
