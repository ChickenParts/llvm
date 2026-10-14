//===-- M68kMemOperandPrinter.h - Memory operands printing ------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
///
/// \file
/// This file contains memory operand printing logics shared between AsmPrinter
//  and MCInstPrinter.
///
//===----------------------------------------------------------------------===//

#ifndef LLVM_LIB_TARGET_M68K_MEMOPERANDPRINTER_M68KINSTPRINTER_H
#define LLVM_LIB_TARGET_M68K_MEMOPERANDPRINTER_M68KINSTPRINTER_H

#include "M68kBaseInfo.h"

#include "llvm/Support/raw_ostream.h"

namespace llvm {
template <class Derived, typename InstTy> class M68kMemOperandPrinter {
  Derived &impl() { return *static_cast<Derived *>(this); }

protected:
  void printARIMem(const InstTy *MI, unsigned OpNum, raw_ostream &O) {
    O << '(';
    impl().printOperand(MI, OpNum, O);
    O << ')';
  }

  void printARIPIMem(const InstTy *MI, unsigned OpNum, raw_ostream &O) {
    O << "(";
    impl().printOperand(MI, OpNum, O);
    O << ")+";
  }

  void printARIPDMem(const InstTy *MI, unsigned OpNum, raw_ostream &O) {
    O << "-(";
    impl().printOperand(MI, OpNum, O);
    O << ")";
  }

  void printARIDMem(const InstTy *MI, unsigned OpNum, raw_ostream &O) {
    O << '(';
    impl().printDisp(MI, OpNum + M68k::MemDisp, O);
    O << ',';
    impl().printOperand(MI, OpNum + M68k::MemBase, O);
    O << ')';
  }

  void printARIIMem(const InstTy *MI, unsigned OpNum, raw_ostream &O) {
    O << '(';
    impl().printDisp(MI, OpNum + M68k::MemDisp, O);
    int64_t IndexSize = MI->getOperand(OpNum + M68k::MemIndexSize).getImm();
    switch (IndexSize & M68k::ARIIBaseDispSizeMask) {
    case M68k::ARIIBaseDispSizeWord:
      O << ":w";
      break;
    case M68k::ARIIBaseDispSizeLong:
      O << ":l";
      break;
    default:
      break;
    }
    O << ',';
    impl().printOperand(MI, OpNum + M68k::MemBase, O);
    if (!MI->getOperand(OpNum + M68k::MemIndex).getReg().isValid()) {
      O << ')';
      return;
    }
    O << ',';
    impl().printOperand(MI, OpNum + M68k::MemIndex, O);
    if ((IndexSize & M68k::ARIIIndexSizeMask) == 0)
      O << ".W";
    int64_t Scale = MI->getOperand(OpNum + M68k::MemScale).getImm();
    if (Scale != 1)
      O << '*' << Scale;
    O << ')';
  }

  void printPCDMem(const InstTy *MI, uint64_t Address, unsigned OpNum,
                   raw_ostream &O) {
    O << '(';
    impl().printDisp(MI, OpNum + M68k::PCRelDisp, O);
    O << ",%pc)";
  }

  void printPCIMem(const InstTy *MI, uint64_t Address, unsigned OpNum,
                   raw_ostream &O) {
    O << '(';
    impl().printDisp(MI, OpNum + M68k::PCRelDisp, O);
    O << ",%pc,";
    impl().printOperand(MI, OpNum + M68k::PCRelIndex, O);
    if (!MI->getOperand(OpNum + M68k::PCRelBriefIndexSize).getImm())
      O << ".W";
    impl().printScale(MI, OpNum + M68k::PCRelBriefScale, O);
    O << ')';
  }

  template <size_t IndexSize>
  void printPCIBDMem(const InstTy *MI, uint64_t Address, unsigned OpNum,
                     raw_ostream &O) {
    static_assert(IndexSize == 16 || IndexSize == 32, "unsupported index size");

    O << '(';
    impl().printDisp(MI, OpNum + M68k::PCRelDisp, O);
    O << ",%pc";
    std::string RegStr;
    raw_string_ostream SS(RegStr);
    impl().printOperand(MI, OpNum + M68k::PCRelIndex, SS);
    if (!RegStr.empty()) {
      O << "," << RegStr;
      O << (IndexSize == 16 ? ".W" : ".L");
    }
    impl().printScale(MI, OpNum + M68k::PCRelScale, O);
    O << ')';
  }

  template <size_t IndexSize, size_t BaseDispSize>
  void printSunPCIBDMem(const InstTy *MI, uint64_t Address, unsigned OpNum,
                        raw_ostream &O) {
    static_assert(IndexSize == 16 || IndexSize == 32,
                  "unsupported index size");
    static_assert(BaseDispSize == 16 || BaseDispSize == 32,
                  "unsupported base displacement size");

    O << "pc@(";
    impl().printDisp(MI, OpNum + M68k::PCRelDisp, O);
    O << (BaseDispSize == 16 ? ":w," : ":l,");
    impl().printOperand(MI, OpNum + M68k::PCRelIndex, O);
    O << (IndexSize == 16 ? ":w" : ":l");
    int64_t Scale = MI->getOperand(OpNum + M68k::PCRelScale).getImm();
    if (Scale != 1)
      O << ':' << Scale;
    O << ')';
  }
};
} // end namespace llvm
#endif
