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
#include "llvm/ADT/Enum.h"
#include "llvm/ADT/StringRef.h"
#include "llvm/MC/MCExpr.h"
#include "llvm/Support/raw_ostream.h"
#include "llvm/TargetParser/Triple.h"

using namespace llvm;

constexpr EnumStringDef<MCAsmInfo::AtSpecifierKind> AtSpecifierDefs[] = {
    {{"GOT32"}, VAXMCExpr::S_GOT32},
    {{"PLT32"}, VAXMCExpr::S_PLT32},
    {{"TPREL32"}, VAXMCExpr::S_TPREL32},
    {{"GOTTPREL32"}, VAXMCExpr::S_GOTTPREL32},
    {{"TLSGD32"}, VAXMCExpr::S_TLSGD32},
    {{"DTPMOD32"}, VAXMCExpr::S_DTPMOD32},
    {{"DTPREL32"}, VAXMCExpr::S_DTPREL32},
};
constexpr auto AtSpecifiers = BUILD_ENUM_STRINGS(AtSpecifierDefs);

static void printSpecifierExpr(const MCAsmInfo &MAI, raw_ostream &OS,
                               const MCSpecifierExpr &Expr);

VAXMCAsmInfo::VAXMCAsmInfo(const Triple &TheTriple,
                           const MCTargetOptions &Options)
    : MCAsmInfoELF(TheTriple, Options) {
  IsLittleEndian = true;
  InternalSymbolPrefix = ".L";
  WeakRefDirective = "\t.weak\t";

  // GNU VAX uses '#' and ';' comments; '#' is line comment.
  CommentString = "#";

  // Target supports emission of debugging information.
  SupportsDebugInformation = true;

  // VAX instructions are variable length, byte aligned.
  MinInstAlignment = 1;

  initializeAtSpecifiers(AtSpecifiers);
  SpecifierExprPrintFn = printSpecifierExpr;
}

static void printSpecifierExpr(const MCAsmInfo &MAI, raw_ostream &OS,
                               const MCSpecifierExpr &Expr) {
  if (Expr.getSpecifier() == 0) {
    MAI.printExpr(OS, *Expr.getSubExpr());
    return;
  }

  VAXMCExpr::Kind Kind;
  unsigned RegNo;
  if (VAXMCExpr::getKind(&Expr, Kind, RegNo)) {
    const MCExpr *Value = Expr.getSubExpr();
    switch (Kind) {
    case VAXMCExpr::Kind::Immediate:
      OS << '$';
      MAI.printExpr(OS, *Value);
      return;
    case VAXMCExpr::Kind::Absolute:
      MAI.printExpr(OS, *Value);
      return;
    case VAXMCExpr::Kind::Deferred:
      OS << '*';
      MAI.printExpr(OS, *Value);
      return;
    case VAXMCExpr::Kind::RegisterIndirect:
      OS << '(' << '%'
         << StringRef(VAXInstPrinter::getRegisterName(
                          getVAXRegisterFromNumbering(RegNo)))
                .lower()
         << ')';
      return;
    case VAXMCExpr::Kind::RegisterAutoDecrement:
      OS << "-(" << '%'
         << StringRef(VAXInstPrinter::getRegisterName(
                          getVAXRegisterFromNumbering(RegNo)))
                .lower()
         << ')';
      return;
    case VAXMCExpr::Kind::RegisterAutoIncrement:
      OS << '(' << '%'
         << StringRef(VAXInstPrinter::getRegisterName(
                          getVAXRegisterFromNumbering(RegNo)))
                .lower()
         << ")+";
      return;
    case VAXMCExpr::Kind::RegisterAutoIncrementDeferred:
      OS << "*(" << '%'
         << StringRef(VAXInstPrinter::getRegisterName(
                          getVAXRegisterFromNumbering(RegNo)))
                .lower()
         << ")+";
      return;
    case VAXMCExpr::Kind::RegisterDisplacement:
      MAI.printExpr(OS, *Value);
      OS << '(' << '%'
         << StringRef(VAXInstPrinter::getRegisterName(
                          getVAXRegisterFromNumbering(RegNo)))
                .lower()
         << ')';
      return;
    case VAXMCExpr::Kind::RegisterDisplacementDeferred:
      OS << '*';
      MAI.printExpr(OS, *Value);
      OS << '(' << '%'
         << StringRef(VAXInstPrinter::getRegisterName(
                          getVAXRegisterFromNumbering(RegNo)))
                .lower()
         << ')';
      return;
    case VAXMCExpr::Kind::Index:
      MAI.printExpr(OS, *Value);
      OS << '[' << '%'
         << StringRef(VAXInstPrinter::getRegisterName(
                          getVAXRegisterFromNumbering(RegNo)))
                .lower()
         << ']';
      return;
    case VAXMCExpr::Kind::GOT32:
      MAI.printExpr(OS, *Value);
      OS << "@GOT32";
      return;
    case VAXMCExpr::Kind::PLT32:
      MAI.printExpr(OS, *Value);
      OS << "@PLT32";
      return;
    case VAXMCExpr::Kind::TPREL32:
      MAI.printExpr(OS, *Value);
      OS << "@TPREL32";
      return;
    case VAXMCExpr::Kind::GOTTPREL32:
      MAI.printExpr(OS, *Value);
      OS << "@GOTTPREL32";
      return;
    case VAXMCExpr::Kind::TLSGD32:
      MAI.printExpr(OS, *Value);
      OS << "@TLSGD32";
      return;
    case VAXMCExpr::Kind::DTPMOD32:
      MAI.printExpr(OS, *Value);
      OS << "@DTPMOD32";
      return;
    case VAXMCExpr::Kind::DTPREL32:
      MAI.printExpr(OS, *Value);
      OS << "@DTPREL32";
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
  MAI.printExpr(OS, *Expr.getSubExpr());
  OS << ')';
}
