//===-- VAXMCAsmInfo.cpp - VAX asm properties -----------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// This file contains the declarations of the VAXMCAsmInfo properties.
//
//===----------------------------------------------------------------------===//

#include "VAXMCAsmInfo.h"
#include "VAXBaseInfo.h"
#include "VAXInstPrinter.h"
#include "VAXMCExpr.h"
#include "llvm/ADT/StringRef.h"
#include "llvm/MC/MCExpr.h"
#include "llvm/Support/raw_ostream.h"
#include "llvm/TargetParser/Triple.h"

using namespace llvm;

void VAXMCAsmInfo::anchor() {}

VAXMCAsmInfo::VAXMCAsmInfo(const Triple & /*TheTriple*/,
                               const MCTargetOptions &Options)
    : MCAsmInfoELF(Options) {
  IsLittleEndian = true;
  InternalSymbolPrefix = ".L";
  WeakRefDirective = "\t.weak\t";
  ExceptionsType = ExceptionHandling::DwarfCFI;

  // VAX assembly requires ".section" before ".bss"
  UsesELFSectionDirectiveForBSS = true;

  // GNU VAX uses '#' and ';' comments; '#' is line comment.
  CommentString = "#";

  // Target supports emission of debugging information.
  SupportsDebugInformation = true;

  // VAX instructions are variable length, byte aligned.
  MinInstAlignment = 1;
}

void VAXMCAsmInfo::printSpecifierExpr(raw_ostream &OS,
                                        const MCSpecifierExpr &Expr) const {
  if (Expr.getSpecifier() == 0) {
    printExpr(OS, *Expr.getSubExpr());
    return;
  }

  VAXMCExpr::Kind Kind;
  unsigned RegNo;
  if (VAXMCExpr::getKind(&Expr, Kind, RegNo)) {
    const MCExpr *Value = Expr.getSubExpr();
    switch (Kind) {
    case VAXMCExpr::Kind::Immediate:
      OS << '$';
      printExpr(OS, *Value);
      return;
    case VAXMCExpr::Kind::Absolute:
      printExpr(OS, *Value);
      return;
    case VAXMCExpr::Kind::Deferred:
      OS << '*';
      printExpr(OS, *Value);
      return;
    case VAXMCExpr::Kind::RegisterIndirect:
      OS << '(' << '%' << StringRef(VAXInstPrinter::getRegisterName(
                                  getVAXRegisterFromNumbering(RegNo)))
                             .lower()
         << ')';
      return;
    case VAXMCExpr::Kind::RegisterAutoIncrement:
      OS << '(' << '%' << StringRef(VAXInstPrinter::getRegisterName(
                                  getVAXRegisterFromNumbering(RegNo)))
                             .lower()
         << ")+";
      return;
    case VAXMCExpr::Kind::RegisterDisplacement:
      printExpr(OS, *Value);
      OS << '(' << '%' << StringRef(VAXInstPrinter::getRegisterName(
                                  getVAXRegisterFromNumbering(RegNo)))
                             .lower()
         << ')';
      return;
    }
  }

  switch (Expr.getSpecifier()) {
  default:
    llvm_unreachable("Invalid kind!");
  case VAX::S_ABS_HI:
    OS << "hi";
    break;
  case VAX::S_ABS_LO:
    OS << "lo";
    break;
  }

  OS << '(';
  printExpr(OS, *Expr.getSubExpr());
  OS << ')';
}
