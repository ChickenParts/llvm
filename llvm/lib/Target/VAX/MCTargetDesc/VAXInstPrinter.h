//= VAXInstPrinter.h - Convert VAX MCInst to asm syntax -------*- C++ -*--//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_LIB_TARGET_VAX_MCTARGETDESC_VAXINSTPRINTER_H
#define LLVM_LIB_TARGET_VAX_MCTARGETDESC_VAXINSTPRINTER_H

#include "llvm/MC/MCInstPrinter.h"

#include "llvm/MC/MCInstPrinter.h"

namespace llvm {

class VAXInstPrinter : public MCInstPrinter {
public:
  VAXInstPrinter(const MCAsmInfo &MAI, const MCInstrInfo &MII,
                 const MCRegisterInfo &MRI)
      : MCInstPrinter(MAI, MII, MRI) {}

  void printInst(const MCInst *MI, uint64_t Address, StringRef Annot,
                 const MCSubtargetInfo &STI, raw_ostream &O) override;
  void printVAXOp(const MCInst *MI, unsigned OpNo, raw_ostream &O);
  void printVAXOp(const MCInst *MI, uint64_t Address, unsigned OpNo,
                  raw_ostream &O) {
    (void)Address;
    printVAXOp(MI, OpNo, O);
  }
  void printOperand(const MCInst *MI, unsigned OpNo, raw_ostream &O);

  std::pair<const char *, uint64_t>
  getMnemonic(const MCInst &MI) const override;
  void printInstruction(const MCInst *MI, uint64_t Address, raw_ostream &O);
  static const char *getRegisterName(MCRegister Reg);
  void printRegName(raw_ostream &OS, MCRegister Reg) override;
  bool printAliasInstr(const MCInst *MI, uint64_t Address, raw_ostream &OS);
};

} // end namespace llvm

#endif // LLVM_LIB_TARGET_VAX_MCTARGETDESC_VAXINSTPRINTER_H
