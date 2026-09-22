//===-- VAXInstPrinter.cpp - Convert VAX MCInst to asm syntax ---------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
// Prints GNU-compatible VAX assembly (`movl %r1, %r2`, `addl3`, `calls`,
// `bnequ`-family aliases, `mtpr`/`mfpr`, `.word` entry masks).
//===----------------------------------------------------------------------===//

#include "VAXInstPrinter.h"
#include "MCTargetDesc/VAXMCTargetDesc.h"
#include "llvm/ADT/StringExtras.h"
#include "llvm/MC/MCAsmInfo.h"
#include "llvm/MC/MCExpr.h"
#include "llvm/MC/MCInst.h"
#include "llvm/MC/MCInstPrinter.h"
#include "llvm/MC/MCSymbol.h"
#include "llvm/Support/Casting.h"
#include <utility>

using namespace llvm;

#define DEBUG_TYPE "asm-printer"

#define PRINT_ALIAS_INSTR
#include "VAXGenAsmWriter.inc"

void VAXInstPrinter::printRegName(raw_ostream &OS, MCRegister Reg) {
  OS << '%' << StringRef(getRegisterName(Reg)).lower();
}

void VAXInstPrinter::printVAXOp(const MCInst *MI, unsigned OpNo,
                                raw_ostream &O) {
  const MCOperand &Op = MI->getOperand(OpNo);
  if (Op.isReg()) {
    printRegName(O, Op.getReg());
    return;
  }
  if (Op.isImm()) {
    O << '$' << Op.getImm();
    return;
  }
  assert(Op.isExpr() && "unexpected VAX operand");
  const MCExpr *E = Op.getExpr();
  if (E->getKind() == MCExpr::Binary) {
    const auto *BE = cast<MCBinaryExpr>(E);
    if (BE->getOpcode() == MCBinaryExpr::Add) {
      const MCExpr *Value = nullptr;
      auto IsTag = [](const MCExpr *Part, StringRef Name) {
        const auto *Sym = dyn_cast<MCSymbolRefExpr>(Part);
        return Sym && Sym->getSymbol().getName() == Name;
      };
      if (IsTag(BE->getLHS(), "%imm"))
        Value = BE->getRHS();
      else if (IsTag(BE->getRHS(), "%imm"))
        Value = BE->getLHS();
      if (Value) {
        O << '$';
        MAI.printExpr(O, *Value);
        return;
      }
      if (IsTag(BE->getLHS(), "%abs"))
        Value = BE->getRHS();
      else if (IsTag(BE->getRHS(), "%abs"))
        Value = BE->getLHS();
      if (Value) {
        MAI.printExpr(O, *Value);
        return;
      }
      if (IsTag(BE->getLHS(), "%deferred"))
        Value = BE->getRHS();
      else if (IsTag(BE->getRHS(), "%deferred"))
        Value = BE->getLHS();
      if (Value) {
        O << '*';
        MAI.printExpr(O, *Value);
        return;
      }
    }
  }
  if (const auto *Base = dyn_cast<MCSymbolRefExpr>(E)) {
    if (Base->getSymbol().getName().starts_with("%")) {
      StringRef Name = Base->getSymbol().getName();
      bool AutoIncrement = Name.ends_with("+");
      if (AutoIncrement)
        Name = Name.drop_back();
      O << '(' << Name << ')';
      if (AutoIncrement)
        O << '+';
      return;
    }
  }
  // The parser and lowering represent displacement(base) as an addition
  // of a constant and a symbol spelling the base register, in either order.
  if (E->getKind() == MCExpr::Binary) {
    const auto *BE = cast<MCBinaryExpr>(E);
    if (BE->getOpcode() == MCBinaryExpr::Add) {
      const MCExpr *L = BE->getLHS(), *R = BE->getRHS();
      if (isa<MCConstantExpr>(R))
        std::swap(L, R);
      const auto *Disp = dyn_cast<MCConstantExpr>(L);
      const auto *Base = dyn_cast<MCSymbolRefExpr>(R);
      if (Disp && Base && Base->getSymbol().getName().starts_with("%")) {
        O << Disp->getValue() << '(' << Base->getSymbol().getName() << ')';
        return;
      }
    }
  }
  MAI.printExpr(O, *E);
}

void VAXInstPrinter::printInst(const MCInst *MI, uint64_t Address,
                               StringRef Annot, const MCSubtargetInfo &STI,
                               raw_ostream &O) {
  printInstruction(MI, Address, O);
  printAnnotation(O, Annot);
}

void VAXInstPrinter::printOperand(const MCInst *MI, unsigned OpNo,
                                  raw_ostream &O) {
  printVAXOp(MI, OpNo, O);
}
