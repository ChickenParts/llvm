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
#include "MCTargetDesc/VAXMCExpr.h"
#include "MCTargetDesc/VAXMCTargetDesc.h"
#include "TargetInfo/VAXTargetInfo.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/ADT/Twine.h"
#include "llvm/MC/MCContext.h"
#include "llvm/MC/MCExpr.h"
#include "llvm/MC/MCInst.h"
#include "llvm/MC/MCSubtargetInfo.h"
#include "llvm/MC/MCSymbol.h"
#include "llvm/MC/TargetRegistry.h"
#include "llvm/Support/Compiler.h"
#include "llvm/Support/Endian.h"
#include "llvm/Support/MathExtras.h"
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

// Decode one operand specifier at Bytes[Off..]. Returns bytes consumed,
// or 0 on failure. Produces an immediate (literal/short-literal) or a
// register; supported displacement operands use the same single expression
// representation as the parser and encoder. Truncated operands fail.
static unsigned decodeSpec(ArrayRef<uint8_t> Bytes, size_t Off, MCInst &MI,
                           bool &IsImm, int64_t &Imm, MCContext &Ctx,
                           unsigned ImmSize = 4) {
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
  uint8_t Reg = B & 0xF;
  if ((B & 0xF0) == 0x40) {
    // A second index prefix is invalid. Check it before recursing so malformed
    // input cannot cause unbounded decoder recursion.
    if (Reg == 15 || Off + 1 >= Bytes.size() ||
        (Bytes[Off + 1] & 0xF0) == 0x40)
      return 0;
    MCInst Base;
    bool BaseIsImm = false;
    int64_t BaseImm = 0;
    unsigned BaseLength =
        decodeSpec(Bytes, Off + 1, Base, BaseIsImm, BaseImm, Ctx, ImmSize);
    if (BaseLength == 0 || Base.getNumOperands() != 1 ||
        !Base.getOperand(0).isExpr())
      return 0;
    VAXMCExpr::Kind BaseKind;
    unsigned BaseReg;
    if (VAXMCExpr::getKind(Base.getOperand(0).getExpr(), BaseKind, BaseReg) &&
        (BaseKind == VAXMCExpr::Kind::Index ||
         BaseKind == VAXMCExpr::Kind::Immediate))
      return 0;
    MI.addOperand(MCOperand::createExpr(VAXMCExpr::createExpr(
        Base.getOperand(0).getExpr(), VAXMCExpr::Kind::Index, Reg, Ctx)));
    IsImm = false;
    return 1 + BaseLength;
  }
  if ((B & 0xF0) == 0x50) {
    MI.addOperand(MCOperand::createReg(getVAXRegisterFromNumbering(Reg)));
    IsImm = false;
    return 1;
  }
  auto registerExpr = [&](VAXMCExpr::Kind Kind) -> const MCExpr * {
    return VAXMCExpr::createRegisterExpr(0, Reg, Kind, Ctx);
  };
  if ((B & 0xF0) == 0x60) {
    MI.addOperand(
        MCOperand::createExpr(registerExpr(VAXMCExpr::Kind::RegisterIndirect)));
    IsImm = false;
    return 1;
  }
  if ((B & 0xF0) == 0x70 && Reg != 15) {
    MI.addOperand(MCOperand::createExpr(
        registerExpr(VAXMCExpr::Kind::RegisterAutoDecrement)));
    IsImm = false;
    return 1;
  }
  if ((B & 0xF0) == 0x80 && Reg != 15) {
    MI.addOperand(MCOperand::createExpr(
        registerExpr(VAXMCExpr::Kind::RegisterAutoIncrement)));
    IsImm = false;
    return 1;
  }
  if ((B & 0xF0) == 0x90 && Reg != 15) {
    MI.addOperand(MCOperand::createExpr(
        registerExpr(VAXMCExpr::Kind::RegisterAutoIncrementDeferred)));
    IsImm = false;
    return 1;
  }
  if (B == 0x9f) {
    if (Bytes.size() - Off < 5)
      return 0;
    uint32_t Address = support::endian::read32le(Bytes.data() + Off + 1);
    const MCExpr *Absolute =
        VAXMCExpr::createExpr(MCConstantExpr::create(Address, Ctx),
                              VAXMCExpr::Kind::Absolute, 0, Ctx);
    MI.addOperand(MCOperand::createExpr(Absolute));
    IsImm = false;
    return 5;
  }
  auto addDisplacement = [&](int64_t D, VAXMCExpr::Kind Kind) {
    MI.addOperand(MCOperand::createExpr(
        VAXMCExpr::createRegisterExpr(D, Reg, Kind, Ctx)));
    IsImm = false;
  };
  // Byte displacement: 0xA0|reg .. 0xAF|reg + 1 byte.
  if ((B & 0xF0) == 0xA0) {
    if (Off + 1 >= Bytes.size())
      return 0;
    int8_t D = (int8_t)Bytes[Off + 1];
    addDisplacement(D, VAXMCExpr::Kind::RegisterDisplacement);
    return 2;
  }
  // Word displacement: 0xC0|reg + 2 bytes; long: 0xE0|reg + 4 bytes.
  if ((B & 0xF0) == 0xC0) {
    if (Off + 2 >= Bytes.size())
      return 0;
    int16_t D = (int16_t)support::endian::read16le(Bytes.data() + Off + 1);
    addDisplacement(D, VAXMCExpr::Kind::RegisterDisplacement);
    return 3;
  }
  if ((B & 0xF0) == 0xE0) {
    if (Off + 4 >= Bytes.size())
      return 0;
    int32_t D = (int32_t)support::endian::read32le(Bytes.data() + Off + 1);
    addDisplacement(D, VAXMCExpr::Kind::RegisterDisplacement);
    return 5;
  }
  // Deferred byte/word/long displacement modes mirror the ordinary modes
  // with the indirection bit set.
  if ((B & 0xF0) == 0xB0) {
    if (Off + 1 >= Bytes.size())
      return 0;
    int8_t D = (int8_t)Bytes[Off + 1];
    addDisplacement(D, VAXMCExpr::Kind::RegisterDisplacementDeferred);
    return 2;
  }
  if ((B & 0xF0) == 0xD0) {
    if (Off + 2 >= Bytes.size())
      return 0;
    int16_t D = (int16_t)support::endian::read16le(Bytes.data() + Off + 1);
    addDisplacement(D, VAXMCExpr::Kind::RegisterDisplacementDeferred);
    return 3;
  }
  if ((B & 0xF0) == 0xF0) {
    if (Off + 4 >= Bytes.size())
      return 0;
    int32_t D = (int32_t)support::endian::read32le(Bytes.data() + Off + 1);
    addDisplacement(D, VAXMCExpr::Kind::RegisterDisplacementDeferred);
    return 5;
  }
  // Immediate payload size is determined by the instruction operand type.
  // Absolute addressing (0x9f) is a distinct addressing mode.
  if (B == 0x8F) {
    if (Bytes.size() - Off - 1 < ImmSize)
      return 0;
    uint64_t Value = 0;
    for (unsigned I = 0; I != ImmSize; ++I)
      Value |= uint64_t(Bytes[Off + 1 + I]) << (I * 8);
    Imm = SignExtend64(Value, ImmSize * 8);
    MI.addOperand(MCOperand::createImm(Imm));
    IsImm = true;
    return 1 + ImmSize;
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
    unsigned N = decodeSpec(Bytes, 1, Tmp, IsImm, Imm, getContext());
    if (!N || Tmp.getNumOperands() != 1) return Fail();
    Instr.setOpcode(VAX::CALLS);
    Instr.addOperand(Tmp.getOperand(0));
    // Decode the callee address using the same operand representation.
    size_t Off = 1 + N;
    MCInst Callee;
    unsigned M = decodeSpec(Bytes, Off, Callee, IsImm, Imm, getContext());
    if (!M) return Fail();
    for (unsigned i = 0; i < Callee.getNumOperands(); ++i)
      Instr.addOperand(Callee.getOperand(i));
    Size = 1 + N + M;
    return MCDisassembler::Success;
  }
  for (const VAXAsmEncoding &Encoding : VAXAsmEncodings) {
    if (Encoding.Byte != Op)
      continue;
    Instr.setOpcode(Encoding.Opcode);
    size_t Offset = 1;
    for (char Format : Encoding.Operands) {
      if (Format == 'p') {
        if (Offset >= Bytes.size())
          return Fail();
        int8_t Displacement = static_cast<int8_t>(Bytes[Offset]);
        if (!tryAddingSymbolicOperand(Instr, Address + Offset + 1 + Displacement,
                                      Address, true, Offset, 1, Offset + 1))
          Instr.addOperand(MCOperand::createImm(Displacement));
        ++Offset;
        continue;
      }
      bool IsImm;
      int64_t Imm;
      unsigned Length = decodeSpec(Bytes, Offset, Instr, IsImm, Imm,
                                   getContext(), getVAXImmediateSize(Format));
      if (Length == 0)
        return Fail();
      Offset += Length;
    }
    Size = Offset;
    return MCDisassembler::Success;
  }
  // Generic integer ops: decode opcode then N specs.
  struct OpEntry { uint8_t Code; unsigned Opc; unsigned NSpecs; };
  static const OpEntry Table[] = {
      {VAXOp::MOVL, VAX::MOVLrm, 2},
      {VAXOp::MOVB, VAX::MOVBrr, 2}, {VAXOp::MOVW, VAX::MOVWrr, 2},
      {VAXOp::MNEGB, VAX::MNEGB, 2}, {VAXOp::CMPL, VAX::CMPL, 2},
      {VAXOp::ADDL2, VAX::ADDL2ri, 2}, {VAXOp::ADDL3, VAX::ADDL3, 3},
      {VAXOp::SUBL2, VAX::SUBL2ri, 2}, {VAXOp::SUBL3, VAX::SUBL3, 3},
      {VAXOp::MULL2, VAX::MULL2, 2}, {VAXOp::MULL3, VAX::MULL3, 3},
      {VAXOp::BISL3, VAX::BISL3, 3}, {VAXOp::BICL3, VAX::BICL3, 3},
      {VAXOp::XORL3, VAX::XORL3, 3}, {VAXOp::MCOML, VAX::MCOML, 2},
      {VAXOp::EXTZV, VAX::EXTZV, 4}, {VAXOp::INSV, VAX::INSVrr, 4},
      {VAXOp::ASHL, VAX::ASHL, 3}, {VAXOp::MNEGL, VAX::MNEGL, 2},
      {VAXOp::INCL, VAX::INCL, 1}, {VAXOp::DECL, VAX::DECL, 1},
      {VAXOp::TSTL, VAX::TSTL, 1}, {VAXOp::CLRL, VAX::CLRL, 1},
      {VAXOp::PUSHL, VAX::PUSHL, 1}, {VAXOp::PUSHAB, VAX::PUSHAB, 1},
      {VAXOp::MOVAB, VAX::MOVAB, 2}, {VAXOp::MOVZBL, VAX::MOVZBL, 2},
      {VAXOp::MOVZWL, VAX::MOVZWL, 2}, {VAXOp::CVTBL, VAX::CVTBL, 2},
      {VAXOp::CVTWL, VAX::CVTWL, 2}, {VAXOp::JMP, VAX::JMP, 1},
      {VAXOp::JSB, VAX::JSB, 1}, {VAXOp::CALLG, VAX::CALLG, 2},
      {VAXOp::MTPR, VAX::MTPR, 2},
      {VAXOp::MFPR, VAX::MFPR, 2}, {VAXOp::PUSHR, VAX::PUSHR, 1},
      {VAXOp::POPR, VAX::POPR, 1}, {VAXOp::ADWC, VAX::ADWC, 2},
      {VAXOp::MOVQ, VAX::MOVQ, 2}, {VAXOp::SUBB3, VAX::SUBB3, 3},
      {VAXOp::DIVL3, VAX::DIVL3, 3},
  };
  for (auto &E : Table) {
    if (E.Code != Op)
      continue;
    Instr.setOpcode(E.Opc);
    size_t Off = 1;
    for (unsigned i = 0; i < E.NSpecs; ++i) {
      bool IsImm = false;
      int64_t Imm = 0;
      unsigned ImmSize = 4;
      switch (E.Opc) {
      case VAX::MOVBrr: case VAX::MNEGB: case VAX::SUBB3:
        ImmSize = 1;
        break;
      case VAX::MOVWrr: case VAX::PUSHR: case VAX::POPR:
        ImmSize = 2;
        break;
      case VAX::MOVZBL: case VAX::CVTBL: case VAX::ASHL:
        if (i == 0)
          ImmSize = 1;
        break;
      case VAX::MOVZWL: case VAX::CVTWL:
        if (i == 0)
          ImmSize = 2;
        break;
      case VAX::INSVrr:
        if (i == 2)
          ImmSize = 1;
        break;
      case VAX::EXTZV:
        if (i == 1)
          ImmSize = 1;
        break;
      case VAX::MOVQ:
        ImmSize = 8;
        break;
      default:
        break;
      }

      unsigned N = decodeSpec(Bytes, Off, Instr, IsImm, Imm, getContext(), ImmSize);
      if (!N) return Fail();
      Off += N;
    }
    bool HasDef = true;
    switch (E.Opc) {
    case VAX::CMPL: case VAX::TSTL: case VAX::PUSHL: case VAX::PUSHAB:
    case VAX::JMP: case VAX::JSB: case VAX::CALLG: case VAX::MTPR: case VAX::PUSHR:
    case VAX::POPR:
      HasDef = false;
      break;
    default:
      break;
    }
    if (HasDef) {
      SmallVector<MCOperand, 4> Ops(Instr.begin(), Instr.end());
      Instr.clear();
      Instr.addOperand(Ops.back());
      switch (E.Opc) {
      case VAX::ADDL2ri: case VAX::SUBL2ri: case VAX::MULL2:
      case VAX::ADWC: case VAX::INCL: case VAX::DECL:
        Instr.addOperand(Ops.back());
        break;
      default:
        break;
      }
      for (unsigned I = 0; I + 1 < Ops.size(); ++I)
        Instr.addOperand(Ops[I]);
    }
    Size = Off;
    return MCDisassembler::Success;
  }
  return Fail();
}
