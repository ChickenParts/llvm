//===-- VAXMCCodeEmitter.cpp - Convert VAX code to machine code -------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
// Native VAX encoder: emits the opcode byte then VAX operand specifiers.
// Operand specifier selection (validated against GNU as/objdump):
//  - register Rn => 0x50|n (0x5C/0x5D/0x5E/0x5F for AP/FP/SP/PC)
//  - small constant 0..63 => single byte literal
//  - other immediates => immediate spec 0x8F + operand-width LE value
//  - symbolic => PC-relative spec 0xEF + disp32 (R_VAX_PC32), or 0x8F + abs32
//    (R_VAX_32) for `$sym` immediates
//  - frame/base+disp from ISel (register + imm) => byte/word/long
//    displacement specifier with R_VAX_PC32 for symbolic displacements
//  - branches => opcode + int8 displacement (R_VAX_PC8); BRW => opcode +
//    int16 displacement (R_VAX_PC16)
//===----------------------------------------------------------------------===//

#include "MCTargetDesc/VAXBaseInfo.h"
#include "MCTargetDesc/VAXFixupKinds.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/ADT/Statistic.h"
#include "llvm/ADT/StringSwitch.h"
#include "llvm/MC/MCCodeEmitter.h"
#include "llvm/MC/MCContext.h"
#include "llvm/MC/MCExpr.h"
#include "llvm/MC/MCFixup.h"
#include "llvm/MC/MCInst.h"
#include "llvm/MC/MCInstrInfo.h"
#include "llvm/MC/MCSubtargetInfo.h"
#include "llvm/MC/MCSymbol.h"
#include "llvm/Support/Casting.h"
#include "llvm/Support/MathExtras.h"
#include "llvm/Support/EndianStream.h"
#include <cassert>
#include <cstdint>

#define DEBUG_TYPE "mccodeemitter"

STATISTIC(MCNumEmitted, "Number of MC instructions emitted");

namespace llvm {

namespace {

class VAXMCCodeEmitter : public MCCodeEmitter {
  const MCInstrInfo &MCII;
  MCContext &Ctx;

public:
  VAXMCCodeEmitter(const MCInstrInfo &MCII, MCContext &C)
      : MCII(MCII), Ctx(C) {}

  unsigned getVAXOpValue(const MCInst &MI, unsigned OpNo,
                         SmallVectorImpl<MCFixup> &Fixups,
                         const MCSubtargetInfo &STI) const {
    // Only used by TableGen hooks; real emission happens in
    // encodeInstruction. Return 0.
    return 0;
  }
  unsigned getBranchTargetOpValue(const MCInst &MI, unsigned OpNo,
                                  SmallVectorImpl<MCFixup> &Fixups,
                                  const MCSubtargetInfo &STI) const {
    return 0;
  }
  unsigned getCallTargetOpValue(const MCInst &MI, unsigned OpNo,
                                SmallVectorImpl<MCFixup> &Fixups,
                                const MCSubtargetInfo &STI) const {
    return 0;
  }

  void encodeInstruction(const MCInst &MI, SmallVectorImpl<char> &CB,
                         SmallVectorImpl<MCFixup> &Fixups,
                         const MCSubtargetInfo &STI) const override;

private:
  void emitSpec(const MCOperand &Op, bool IsCallTarget, bool IsBranchTarget,
                SmallVectorImpl<char> &CB,
                SmallVectorImpl<MCFixup> &Fixups, unsigned ImmSize = 4) const;
  void emitReg(uint8_t Mode, unsigned RegNo, SmallVectorImpl<char> &CB) const {
    CB.push_back(char(Mode | (RegNo & 0xF)));
  }
};

} // end anonymous namespace

// Classify an MCExpr: returns (isSymbolic, isAddWithRegSym).
static unsigned regSymNum(const MCExpr *E);

static bool exprIsRegSym(const MCExpr *E) {
  if (E->getKind() != MCExpr::SymbolRef)
    return false;
  StringRef N = cast<MCSymbolRefExpr>(E)->getSymbol().getName();
  return N.starts_with("%") && regSymNum(E) != 0xff;
}

static unsigned regSymNum(const MCExpr *E) {
  StringRef N = cast<MCSymbolRefExpr>(E)->getSymbol().getName().drop_front(1);
  if (N.ends_with("+"))
    N = N.drop_back();
  return StringSwitch<unsigned>(N)
      .Case("r0", 0).Case("r1", 1).Case("r2", 2).Case("r3", 3)
      .Case("r4", 4).Case("r5", 5).Case("r6", 6).Case("r7", 7)
      .Case("r8", 8).Case("r9", 9).Case("r10", 10).Case("r11", 11)
      .Case("ap", 12).Case("fp", 13).Case("sp", 14).Case("pc", 15)
      .Default(0xff);
}

static bool exprHasVAXTag(const MCExpr *E, StringRef Tag,
                          const MCExpr *&Value) {
  if (E->getKind() != MCExpr::Binary)
    return false;
  const auto *BE = cast<MCBinaryExpr>(E);
  if (BE->getOpcode() != MCBinaryExpr::Add)
    return false;
  auto IsTag = [Tag](const MCExpr *Part) {
    const auto *Sym = dyn_cast<MCSymbolRefExpr>(Part);
    return Sym && Sym->getSymbol().getName() == Tag;
  };
  if (IsTag(BE->getLHS())) {
    Value = BE->getRHS();
    return true;
  }
  if (IsTag(BE->getRHS())) {
    Value = BE->getLHS();
    return true;
  }
  return false;
}

void VAXMCCodeEmitter::emitSpec(const MCOperand &Op, bool IsCallTarget,
                                bool IsBranchTarget,
                                SmallVectorImpl<char> &CB,
                                SmallVectorImpl<MCFixup> &Fixups,
                                unsigned ImmSize) const {
  if (Op.isReg()) {
    emitReg(0x50, getVAXRegisterNumbering(Op.getReg()), CB);
    return;
  }
  int64_t V;
  if (Op.isExpr()) {
    const MCExpr *ValueExpr = nullptr;
    if (exprHasVAXTag(Op.getExpr(), "%abs", ValueExpr)) {
      CB.push_back(char(0x9F));
      if (ValueExpr->evaluateAsAbsolute(V)) {
        support::endian::write<uint32_t>(CB, uint32_t(V),
                                         llvm::endianness::little);
      } else {
        size_t Off = CB.size();
        support::endian::write<uint32_t>(CB, 0, llvm::endianness::little);
        Fixups.push_back(MCFixup::create(Off, ValueExpr, VAX::FIXUP_VAX_32));
      }
      return;
    }
    if (exprHasVAXTag(Op.getExpr(), "%imm", ValueExpr)) {
      CB.push_back(char(0x8F));
      if (ValueExpr->evaluateAsAbsolute(V)) {
        if (!isIntN(ImmSize * 8, V) && !isUIntN(ImmSize * 8, V)) {
          Ctx.reportError(SMLoc(), "immediate is out of range for operand width");
          return;
        }
        for (unsigned I = 0; I != ImmSize; ++I)
          CB.push_back(char(uint64_t(V) >> (I * 8)));
      } else {
        size_t Off = CB.size();
        for (unsigned I = 0; I != ImmSize; ++I)
          CB.push_back(char(0));
        MCFixupKind Kind = ImmSize == 1 ? VAX::FIXUP_VAX_8
                           : ImmSize == 2 ? VAX::FIXUP_VAX_16
                                          : VAX::FIXUP_VAX_32;
        Fixups.push_back(MCFixup::create(Off, ValueExpr, Kind));
      }
      return;
    }
    if (exprHasVAXTag(Op.getExpr(), "%deferred", ValueExpr)) {
      // Use the long deferred PC-relative specifier so any 32-bit target is
      // representable without needing instruction relaxation.
      CB.push_back(char(0xFF));
      size_t Off = CB.size();
      support::endian::write<int32_t>(CB, 0, llvm::endianness::little);
      Fixups.push_back(
          MCFixup::create(Off, ValueExpr, VAX::FIXUP_VAX_PC32, true));
      return;
    }
  }
  if (Op.isImm() || (Op.isExpr() && Op.getExpr()->evaluateAsAbsolute(V))) {
    if (Op.isImm())
      V = Op.getImm();
    if (!isIntN(ImmSize * 8, V) && !isUIntN(ImmSize * 8, V)) {
      Ctx.reportError(SMLoc(), "immediate is out of range for operand width");
      return;
    }
    if (V >= 0 && V <= 63) {
      CB.push_back(char(V));
      return;
    }
    CB.push_back(char(0x8F));
    for (unsigned I = 0; I != ImmSize; ++I)
      CB.push_back(char(uint64_t(V) >> (I * 8)));
    return;
  }
  assert(Op.isExpr());
  const MCExpr *E = Op.getExpr();
  // `D(B)` from ISel lowering arrives as FrameIndex already resolved to
  // (FP + imm) via eliminateFrameIndex, or as Add(regsym, disp).
  if (E->getKind() == MCExpr::Binary) {
    const auto *BE = cast<MCBinaryExpr>(E);
    if (BE->getOpcode() == MCBinaryExpr::Add) {
      const MCExpr *L = BE->getLHS(), *R = BE->getRHS();
      const MCExpr *RegE = nullptr, *DispE = nullptr;
      if (exprIsRegSym(L)) { RegE = L; DispE = R; }
      else if (exprIsRegSym(R)) { RegE = R; DispE = L; }
      if (RegE) {
        unsigned RN = regSymNum(RegE);
        // Constant displacement => byte/word/long displacement spec.
        int64_t D = 0;
        if (DispE->getKind() == MCExpr::Constant) {
          D = cast<MCConstantExpr>(DispE)->getValue();
          if (D >= -128 && D <= 127) {
            emitReg(0xA0, RN, CB);
            CB.push_back(char(D & 0xFF));
            return;
          }
          if (D >= -32768 && D <= 32767) {
            emitReg(0xC0, RN, CB);
            support::endian::write<int16_t>(CB, (int16_t)D,
                                            llvm::endianness::little);
            return;
          }
          emitReg(0xE0, RN, CB);
          support::endian::write<int32_t>(CB, (int32_t)D,
                                          llvm::endianness::little);
          return;
        }
        // Symbolic displacement => long displacement + R_VAX_PC32.
        emitReg(0xE0, RN, CB);
        size_t Off = CB.size();
        support::endian::write<int32_t>(CB, 0, llvm::endianness::little);
        Fixups.push_back(MCFixup::create(Off, DispE, VAX::FIXUP_VAX_PC32));
        return;
      }
    }
  }
  if (E->getKind() == MCExpr::SymbolRef && exprIsRegSym(E)) {
    StringRef Name = cast<MCSymbolRefExpr>(E)->getSymbol().getName();
    if (Name.ends_with("+"))
      emitReg(0x80, regSymNum(E), CB);
    else
      emitReg(0x60, regSymNum(E), CB);
    return;
  }
  // Plain symbolic: PC-relative long displacement (matches GNU as for
  // `movl sym, %r0` => D0 EF ....) or absolute for `$sym`.
  if (IsCallTarget || IsBranchTarget || true) {
    // Default PC-relative long displacement. VAX PC-relative fields are
    // based at the byte after the displacement, not at its first byte.
    CB.push_back(char(0xEF));
    size_t Off = CB.size();
    support::endian::write<int32_t>(CB, 0, llvm::endianness::little);
    Fixups.push_back(MCFixup::create(Off, E, VAX::FIXUP_VAX_PC32, true));
    return;
  }
}

void VAXMCCodeEmitter::encodeInstruction(
    const MCInst &MI, SmallVectorImpl<char> &CB,
    SmallVectorImpl<MCFixup> &Fixups,
    const MCSubtargetInfo & /*STI*/) const {
  unsigned Opc = MI.getOpcode();
  const MCInstrDesc &Desc = MCII.get(Opc);
  // Opcode byte is stored in the low 8 bits of the TsFlags-free `Op` field:
  // retrieve via the instruction name map instead. Every VAX def carries
  // its opcode in the TableGen `Op` field; get it from Size-prefixed table
  // via MCInstrInfo flags is complex, so switch on opcode enum directly.
  uint8_t OpByte = 0;
  unsigned NumOps = MI.getNumOperands();
  bool IsBranch = Desc.isBranch();
  bool IsCall = Desc.isCall();


  switch (Opc) {
  case VAX::RET: OpByte = VAXOp::RET; break;
  case VAX::NOP: OpByte = VAXOp::NOP; break;
  case VAX::HALT: OpByte = VAXOp::HALT; break;
  case VAX::BEQL: OpByte = VAXOp::BEQL; break;
  case VAX::BNEQ: OpByte = VAXOp::BNEQ; break;
  case VAX::BGTR: OpByte = VAXOp::BGTR; break;
  case VAX::BGEQ: OpByte = VAXOp::BGEQ; break;
  case VAX::BLEQ: OpByte = VAXOp::BLEQ; break;
  case VAX::BLSS: OpByte = VAXOp::BLSS; break;
  case VAX::BLSSU: case VAX::BCS: OpByte = VAXOp::BLSSU; break;
  case VAX::BGEQU: case VAX::BCC: OpByte = VAXOp::BGEQU; break;
  case VAX::BVC: OpByte = VAXOp::BVC; break;
  case VAX::BVS: OpByte = VAXOp::BVS; break;
  case VAX::BRB: OpByte = VAXOp::BRB; break;
  case VAX::BRW: OpByte = VAXOp::BRW; break;
  case VAX::JMP: OpByte = VAXOp::JMP; break;
  case VAX::JSB: OpByte = VAXOp::JSB; break;
  case VAX::CALLS: OpByte = VAXOp::CALLS; break;
  case VAX::CALLG: OpByte = VAXOp::CALLG; break;
  case VAX::MOVLrr: case VAX::MOVLri: case VAX::MOVLriSP:
  case VAX::MOVLrm: case VAX::MOVLmr:
  case VAX::MOVLmi:
    OpByte = VAXOp::MOVL; break;
  case VAX::MOVWrr: case VAX::MOVWri: case VAX::MOVWmr: OpByte = VAXOp::MOVW; break;
  case VAX::MOVBrr: case VAX::MOVBri: case VAX::MOVBmr: case VAX::MOVBmi:
    OpByte = VAXOp::MOVB; break;
  case VAX::MOVZBL: OpByte = VAXOp::MOVZBL; break;
  case VAX::MOVZWL: OpByte = VAXOp::MOVZWL; break;
  case VAX::CVTBL: OpByte = VAXOp::CVTBL; break;
  case VAX::CVTWL: OpByte = VAXOp::CVTWL; break;
  case VAX::CLRL: case VAX::CLRLm: OpByte = VAXOp::CLRL; break;
  case VAX::CLRBm: OpByte = VAXOp::CLRB; break;
  case VAX::ADDL2rr: case VAX::ADDL2ri: case VAX::ADDL2riSP:
    OpByte = VAXOp::ADDL2; break;
  case VAX::ADDL3: OpByte = VAXOp::ADDL3; break;
  case VAX::SUBL2rr: case VAX::SUBL2ri: case VAX::SUBL2riSP:
    OpByte = VAXOp::SUBL2; break;
  case VAX::SUBL3: OpByte = VAXOp::SUBL3; break;
  case VAX::MULL2: OpByte = VAXOp::MULL2; break;
  case VAX::MULL3: OpByte = VAXOp::MULL3; break;
  case VAX::DIVL3: OpByte = VAXOp::DIVL3; break;
  case VAX::BISL3: OpByte = VAXOp::BISL3; break;
  case VAX::BICL3: OpByte = VAXOp::BICL3; break;
  case VAX::XORL3: OpByte = VAXOp::XORL3; break;
  case VAX::MCOML: OpByte = VAXOp::MCOML; break;
  case VAX::INSVrr: case VAX::INSVmr: OpByte = VAXOp::INSV; break;
  case VAX::EXTZV: OpByte = VAXOp::EXTZV; break;
  case VAX::ASHL: case VAX::ASHLri: OpByte = VAXOp::ASHL; break;
  case VAX::MNEGL: case VAX::MNEGLri: OpByte = VAXOp::MNEGL; break;
  case VAX::MNEGB: OpByte = VAXOp::MNEGB; break;
  case VAX::INCL: OpByte = VAXOp::INCL; break;
  case VAX::DECL: OpByte = VAXOp::DECL; break;
  case VAX::ADWC: OpByte = VAXOp::ADWC; break;
  case VAX::SUBB3: OpByte = VAXOp::SUBB3; break;
  case VAX::MOVQ: OpByte = VAXOp::MOVQ; break;
  case VAX::CMPL: case VAX::CMPLri: OpByte = VAXOp::CMPL; break;
  case VAX::TSTL: case VAX::TSTLm: OpByte = VAXOp::TSTL; break;
  case VAX::PUSHR: OpByte = VAXOp::PUSHR; break;
  case VAX::POPR: OpByte = VAXOp::POPR; break;
  case VAX::PUSHL: OpByte = VAXOp::PUSHL; break;
  case VAX::PUSHAB: OpByte = VAXOp::PUSHAB; break;
  case VAX::MOVAB: OpByte = VAXOp::MOVAB; break;
  case VAX::MTPR: OpByte = VAXOp::MTPR; break;
  case VAX::MFPR: case VAX::MFPRm: OpByte = VAXOp::MFPR; break;
  case VAX::ENTRY_MASK: case VAX::ADJCALLSTACKDOWN: case VAX::ADJCALLSTACKUP:
    return; // pseudos emit nothing
  default: {
    for (const VAXAsmEncoding &Encoding : VAXAsmEncodings) {
      if (Encoding.Opcode != Opc)
        continue;
      CB.push_back(char(Encoding.Byte));
      ++MCNumEmitted;
      assert(NumOps == Encoding.Operands.size() && "wrong VAX operand count");
      for (unsigned I = 0; I != NumOps; ++I) {
        const MCOperand &Operand = MI.getOperand(I);
        const char Format = Encoding.Operands[I];
        if (Format != 'p') {
          emitSpec(Operand, false, false, CB, Fixups,
                   getVAXImmediateSize(Format));
          continue;
        }
        int64_t Value;
        if (Operand.isImm() ||
            (Operand.isExpr() &&
             Operand.getExpr()->evaluateAsAbsolute(Value))) {
          if (Operand.isImm())
            Value = Operand.getImm();
          if (!isInt<8>(Value)) {
            Ctx.reportError(MI.getLoc(), "branch displacement must fit in a byte");
            return;
          }
          CB.push_back(char(Value));
        } else if (Operand.isExpr() && !exprIsRegSym(Operand.getExpr())) {
          const size_t Offset = CB.size();
          CB.push_back(0);
          Fixups.push_back(MCFixup::create(Offset, Operand.getExpr(),
                                          VAX::FIXUP_VAX_PC8, true));
        } else {
          Ctx.reportError(MI.getLoc(), "invalid branch target");
          return;
        }
      }
      return;
    }
    llvm_unreachable("unknown VAX opcode in encoder");
  }
  }

  CB.push_back(char(OpByte));
  ++MCNumEmitted;

  // RET may carry return-value register metadata from code generation.
  // Operand-less instructions never encode those extra MC operands.
  if (Opc == VAX::RET || Opc == VAX::NOP || Opc == VAX::HALT)
    return;

  // Branches: int8 (BRB family) or int16 (BRW) displacement.
  if (Opc == VAX::BRW) {
    const MCOperand &Op = MI.getOperand(0);
    if (Op.isImm()) {
      support::endian::write<int16_t>(CB, (int16_t)Op.getImm(),
                                      llvm::endianness::little);
    } else {
      int64_t Value;
      if (Op.getExpr()->evaluateAsAbsolute(Value)) {
        support::endian::write<int16_t>(CB, (int16_t)Value,
                                        llvm::endianness::little);
        return;
      }
      size_t Off = CB.size();
      support::endian::write<int16_t>(CB, 0, llvm::endianness::little);
      Fixups.push_back(
          MCFixup::create(Off, Op.getExpr(), VAX::FIXUP_VAX_PC16, true));
    }
    return;
  }
  if (IsBranch && Opc != VAX::JMP && Opc != VAX::JSB) {
    const MCOperand &Op = MI.getOperand(0);
    int64_t V;
    if (Op.isImm()) {
      CB.push_back(char(Op.getImm() & 0xFF));
    } else if (Op.getExpr()->evaluateAsAbsolute(V)) {
      CB.push_back(char(V & 0xff));
    } else {
      size_t Off = CB.size();
      CB.push_back(char(0));
      Fixups.push_back(
          MCFixup::create(Off, Op.getExpr(), VAX::FIXUP_VAX_PC8, true));
    }
    return;
  }
  // Instruction operands are stored with definitions first and may contain
  // tied uses. The architecture encodes each operand once, sources first.
  SmallVector<unsigned, 4> OperandOrder;
  unsigned NumDefs = Desc.getNumDefs();
  for (unsigned I = NumDefs; I < NumOps; ++I)
    if (Desc.getOperandConstraint(I, MCOI::TIED_TO) < 0)
      OperandOrder.push_back(I);
  for (unsigned I = 0; I < NumDefs; ++I)
    OperandOrder.push_back(I);

  for (unsigned I = 0; I < OperandOrder.size(); ++I) {
    unsigned ImmSize = 4;
    switch (Opc) {
    case VAX::MOVBrr: case VAX::MOVBri: case VAX::MOVBmr: case VAX::MOVBmi:
    case VAX::MNEGB: case VAX::SUBB3:
      ImmSize = 1;
      break;
    case VAX::MOVWrr: case VAX::MOVWri: case VAX::MOVWmr:
    case VAX::PUSHR: case VAX::POPR:
      ImmSize = 2;
      break;
    case VAX::MOVZBL: case VAX::CVTBL: case VAX::ASHL: case VAX::ASHLri:
      if (I == 0)
        ImmSize = 1;
      break;
    case VAX::MOVZWL: case VAX::CVTWL:
      if (I == 0)
        ImmSize = 2;
      break;
    case VAX::INSVrr: case VAX::INSVmr:
      if (I == 2)
        ImmSize = 1;
      break;
    case VAX::EXTZV:
      if (I == 1)
        ImmSize = 1;
      break;
    case VAX::MOVQ:
      ImmSize = 8;
      break;
    default:
      break;
    }
    emitSpec(MI.getOperand(OperandOrder[I]), IsCall, false, CB, Fixups,
             ImmSize);
  }

}


} // end namespace llvm

llvm::MCCodeEmitter *
llvm::createVAXMCCodeEmitter(const MCInstrInfo &InstrInfo, MCContext &Context) {
  return new VAXMCCodeEmitter(InstrInfo, Context);
}
