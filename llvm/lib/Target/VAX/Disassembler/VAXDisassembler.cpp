//===- VAXDisassembler.cpp - Disassembler for VAX -----------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
// Manual VAX decoder: VAX instructions are variable length (opcode +
// operand specifiers), which TableGen's fixed-width decoder cannot model.
// This decoder recognizes the integer subset emitted by the backend and
// validated against GNU objdump; unknown opcodes Fail cleanly.
//===----------------------------------------------------------------------===//

#include "VAXDisassembler.h"

#include "MCTargetDesc/VAXBaseInfo.h"
#include "MCTargetDesc/VAXMCTargetDesc.h"
#include "TargetInfo/VAXTargetInfo.h"
#include "llvm/MC/MCContext.h"
#include "llvm/MC/MCInst.h"
#include "llvm/MC/MCSubtargetInfo.h"
#include "llvm/MC/TargetRegistry.h"
#include "llvm/Support/Compiler.h"
#include "llvm/Support/Endian.h"
#include "llvm/Support/raw_ostream.h"

#define DEBUG_TYPE "vax-disassembler"

using namespace llvm;

typedef MCDisassembler::DecodeStatus DecodeStatus;

static MCDisassembler *createVAXDisassembler(const Target & /*T*/,
                                             const MCSubtargetInfo &STI,
                                             MCContext &Ctx) {
  return new VAXDisassembler(STI, Ctx);
}

extern "C" LLVM_ABI LLVM_EXTERNAL_VISIBILITY void
LLVMInitializeVAXDisassembler() {
  TargetRegistry::RegisterMCDisassembler(getTheVAXTarget(),
                                         createVAXDisassembler);
}

VAXDisassembler::VAXDisassembler(const MCSubtargetInfo &STI, MCContext &Ctx)
    : MCDisassembler(STI, Ctx) {}

static unsigned regFromNum(unsigned N) {
  static const unsigned Map[16] = {
      VAX::R0, VAX::R1, VAX::R2, VAX::R3, VAX::R4, VAX::R5,
      VAX::R6, VAX::R7, VAX::R8, VAX::R9, VAX::R10, VAX::R11,
      VAX::AP, VAX::FP, VAX::SP, VAX::PC};
  return Map[N & 15];
}

// Decode one operand specifier at Bytes[Off..]. Returns bytes consumed,
// or 0 on failure. Produces an immediate (literal/short-literal) or a
// register; complex memory specifiers decode to (base, disp) immediates
// best-effort and Fail when out of range.
static unsigned decodeSpec(ArrayRef<uint8_t> Bytes, size_t Off, MCInst &MI,
                           bool &IsImm, int64_t &Imm) {
  if (Off >= Bytes.size())
    return 0;
  uint8_t B = Bytes[Off];
  // Short literal: 0x00-0x3F => value 0..63.
  if (B <= 0x3F) {
    MI.addOperand(MCOperand::createImm(B));
    IsImm = true;
    Imm = B;
    return 1;
  }
  // Literal nibble forms 0x80-0x8F handled as immediates 0..15 by mode below.
  uint8_t Mode = B >> 4;
  uint8_t Reg = B & 0xF;
  switch (Mode) {
  case 0x5: // register
    MI.addOperand(MCOperand::createReg(regFromNum(Reg)));
    IsImm = false;
    return 1;
  case 0x8: // short literal / immediate byte follows for some
  case 0x9:
  case 0xA:
  case 0xB:
    // Simplified: treat as register+displacement forms below.
    break;
  default:
    break;
  }
  // Byte displacement: 0xA0|reg .. 0xAF|reg + 1 byte.
  if ((B & 0xF0) == 0xA0) {
    if (Off + 1 >= Bytes.size())
      return 0;
    int8_t D = (int8_t)Bytes[Off + 1];
    MI.addOperand(MCOperand::createReg(regFromNum(Reg)));
    MI.addOperand(MCOperand::createImm(D));
    IsImm = false;
    return 2;
  }
  // Word displacement: 0xC0|reg + 2 bytes; long: 0xE0|reg + 4 bytes.
  if ((B & 0xF0) == 0xC0) {
    if (Off + 2 >= Bytes.size())
      return 0;
    int16_t D = (int16_t)support::endian::read16le(Bytes.data() + Off + 1);
    MI.addOperand(MCOperand::createReg(regFromNum(Reg)));
    MI.addOperand(MCOperand::createImm(D));
    IsImm = false;
    return 3;
  }
  if ((B & 0xF0) == 0xE0) {
    if (Off + 4 >= Bytes.size())
      return 0;
    int32_t D = (int32_t)support::endian::read32le(Bytes.data() + Off + 1);
    MI.addOperand(MCOperand::createReg(regFromNum(Reg)));
    MI.addOperand(MCOperand::createImm(D));
    IsImm = false;
    return 5;
  }
  // Absolute / immediate long: 0x9F / 0x8F + 4 bytes.
  if (B == 0x8F || B == 0x9F) {
    if (Off + 4 >= Bytes.size())
      return 0;
    int32_t D = (int32_t)support::endian::read32le(Bytes.data() + Off + 1);
    MI.addOperand(MCOperand::createImm(D));
    IsImm = true;
    Imm = D;
    return 5;
  }
  return 0;
}

DecodeStatus VAXDisassembler::getInstruction(MCInst &Instr, uint64_t &Size,
                                             ArrayRef<uint8_t> Bytes,
                                             uint64_t Address,
                                             raw_ostream &) const {
  if (Bytes.empty())
    return MCDisassembler::Fail;
  uint8_t Op = Bytes[0];
  auto Fail = [&] { Size = 0; return MCDisassembler::Fail; };
  // Single-byte, operand-less.
  if (Op == VAXOp::RET) { Instr.setOpcode(VAX::RET); Size = 1; return MCDisassembler::Success; }
  if (Op == VAXOp::NOP) { Instr.setOpcode(VAX::NOP); Size = 1; return MCDisassembler::Success; }
  if (Op == VAXOp::HALT) { Instr.setOpcode(VAX::HALT); Size = 1; return MCDisassembler::Success; }
  // Branches with byte displacement.
  auto branchOp = [&](unsigned Opc) -> DecodeStatus {
    if (Bytes.size() < 2) return Fail();
    Instr.setOpcode(Opc);
    int8_t D = (int8_t)Bytes[1];
    if (!tryAddingSymbolicOperand(Instr, (int64_t)Address + 2 + D, Address,
                                  true, 1, 1, 2))
      Instr.addOperand(MCOperand::createImm(D));
    Size = 2;
    return MCDisassembler::Success;
  };
  switch (Op) {
  case VAXOp::BRB: return branchOp(VAX::BRB);
  case VAXOp::BNEQ: return branchOp(VAX::BNEQ);
  case VAXOp::BEQL: return branchOp(VAX::BEQL);
  case VAXOp::BGTR: return branchOp(VAX::BGTR);
  case VAXOp::BLEQ: return branchOp(VAX::BLEQ);
  case VAXOp::BGEQ: return branchOp(VAX::BGEQ);
  case VAXOp::BLSS: return branchOp(VAX::BLSS);
  case VAXOp::BGEQU: return branchOp(VAX::BCC);
  case VAXOp::BLSSU: return branchOp(VAX::BCS);
  case VAXOp::BVC: return branchOp(VAX::BVC);
  case VAXOp::BVS: return branchOp(VAX::BVS);
  default: break;
  }
  if (Op == VAXOp::BRW) {
    if (Bytes.size() < 3) return Fail();
    int16_t D = (int16_t)support::endian::read16le(Bytes.data() + 1);
    Instr.setOpcode(VAX::BRW);
    if (!tryAddingSymbolicOperand(Instr, (int64_t)Address + 3 + D, Address,
                                  true, 1, 2, 3))
      Instr.addOperand(MCOperand::createImm(D));
    Size = 3;
    return MCDisassembler::Success;
  }
  // CALLS: FB <nargs-spec> <callee-spec>.
  if (Op == VAXOp::CALLS) {
    MCInst Tmp;
    bool IsImm = false;
    int64_t Imm = 0;
    unsigned N = decodeSpec(Bytes, 1, Tmp, IsImm, Imm);
    if (!N || Tmp.getNumOperands() != 1) return Fail();
    Instr.setOpcode(VAX::CALLS);
    Instr.addOperand(Tmp.getOperand(0));
    // Callee: PC-relative long displacement spec (EF AF FA ..) or absolute.
    size_t Off = 1 + N;
    MCInst Callee;
    unsigned M = decodeSpec(Bytes, Off, Callee, IsImm, Imm);
    if (!M) return Fail();
    for (unsigned i = 0; i < Callee.getNumOperands(); ++i)
      Instr.addOperand(Callee.getOperand(i));
    Size = 1 + N + M;
    return MCDisassembler::Success;
  }
  // Generic 2/3-operand integer ops: decode opcode then N specs.
  struct OpEntry { uint8_t Code; unsigned Opc; unsigned NSpecs; };
  static const OpEntry Table[] = {
      {VAXOp::MOVL, VAX::MOVLrm, 2}, {VAXOp::CMPL, VAX::CMPL, 2},
      {VAXOp::ADDL2, VAX::ADDL2ri, 2}, {VAXOp::ADDL3, VAX::ADDL3, 3},
      {VAXOp::SUBL2, VAX::SUBL2ri, 2}, {VAXOp::SUBL3, VAX::SUBL3, 3},
      {VAXOp::MULL2, VAX::MULL2, 2}, {VAXOp::MULL3, VAX::MULL3, 3},
      {VAXOp::BISL3, VAX::BISL3, 3}, {VAXOp::BICL3, VAX::BICL3, 3},
      {VAXOp::XORL3, VAX::XORL3, 3}, {VAXOp::MCOML, VAX::MCOML, 2},
      {VAXOp::ASHL, VAX::ASHL, 3}, {VAXOp::MNEGL, VAX::MNEGL, 2},
      {VAXOp::INCL, VAX::INCL, 1}, {VAXOp::DECL, VAX::DECL, 1},
      {VAXOp::TSTL, VAX::TSTL, 1}, {VAXOp::CLRL, VAX::CLRL, 1},
      {VAXOp::PUSHL, VAX::PUSHL, 1}, {VAXOp::PUSHAB, VAX::PUSHAB, 1},
      {VAXOp::MOVAB, VAX::MOVAB, 2}, {VAXOp::MOVZBL, VAX::MOVZBL, 2},
      {VAXOp::MOVZWL, VAX::MOVZWL, 2}, {VAXOp::CVTBL, VAX::CVTBL, 2},
      {VAXOp::CVTWL, VAX::CVTWL, 2}, {VAXOp::JMP, VAX::JMP, 1},
      {VAXOp::JSB, VAX::JSB, 1}, {VAXOp::MTPR, VAX::MTPR, 2},
      {VAXOp::MFPR, VAX::MFPR, 2}, {VAXOp::PUSHR, VAX::PUSHR, 1},
      {VAXOp::POPR, VAX::POPR, 1}, {VAXOp::ADWC, VAX::ADWC, 2},
      {VAXOp::MOVQ, VAX::MOVQ, 2}, {VAXOp::DIVL3, VAX::DIVL3, 3},
  };
  for (auto &E : Table) {
    if (E.Code != Op)
      continue;
    Instr.setOpcode(E.Opc);
    size_t Off = 1;
    for (unsigned i = 0; i < E.NSpecs; ++i) {
      bool IsImm = false;
      int64_t Imm = 0;
      size_t Before = Instr.getNumOperands();
      unsigned N = decodeSpec(Bytes, Off, Instr, IsImm, Imm);
      if (!N) return Fail();
      (void)Before;
      Off += N;
    }
    Size = Off;
    return MCDisassembler::Success;
  }
  return Fail();
}
