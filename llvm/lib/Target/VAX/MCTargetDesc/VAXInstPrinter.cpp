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
  // Displacement(base): peel `add(sym, disp)` into `disp(sym)`.
  if (E->getKind() == MCExpr::Binary) {
    const auto *BE = cast<MCBinaryExpr>(E);
    if (BE->getOpcode() == MCBinaryExpr::Add) {
      if (const auto *CE = dyn_cast<MCConstantExpr>(BE->getRHS())) {
        MAI.printExpr(O, *BE->getLHS());
        O << '+';
        O << CE->getValue();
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
