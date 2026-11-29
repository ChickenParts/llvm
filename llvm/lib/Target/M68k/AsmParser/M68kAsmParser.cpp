//===-- M68kAsmParser.cpp - Parse M68k assembly to MCInst instructions ----===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "M68kInstrInfo.h"
#include "M68kRegisterInfo.h"
#include "MCTargetDesc/M68kMCAsmInfo.h"
#include "TargetInfo/M68kTargetInfo.h"

#include "llvm/ADT/SmallString.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/ADT/StringExtras.h"
#include "llvm/MC/MCContext.h"
#include "llvm/MC/MCParser/AsmLexer.h"
#include "llvm/MC/MCParser/MCParsedAsmOperand.h"
#include "llvm/MC/MCParser/MCTargetAsmParser.h"
#include "llvm/MC/MCRegisterInfo.h"
#include "llvm/MC/MCStreamer.h"
#include "llvm/MC/MCValue.h"
#include "llvm/MC/TargetRegistry.h"
#include "llvm/Support/Alignment.h"
#include "llvm/Support/MathExtras.h"

#include <sstream>

#define DEBUG_TYPE "m68k-asm-parser"

using namespace llvm;

static cl::opt<bool> RegisterPrefixOptional(
    "m68k-register-prefix-optional", cl::Hidden,
    cl::desc("Enable specifying registers without the % prefix"),
    cl::init(false));

namespace {
/// Parses M68k assembly from a stream.
class M68kAsmParser : public MCTargetAsmParser {
  MCAsmParser &Parser;
  const MCRegisterInfo *MRI;
  bool ParseLegacyFPUControl = false;
  bool ParseSunSyntax = false;
  SmallString<16> LegacyMnemonicStorage;

#define GET_ASSEMBLER_HEADER
#include "M68kGenAsmMatcher.inc"

  // Helpers for Match&Emit.
  bool invalidOperand(SMLoc Loc, const OperandVector &Operands,
                      const uint64_t &ErrorInfo);
  bool missingFeature(SMLoc Loc, const uint64_t &ErrorInfo);
  bool emit(MCInst &Inst, SMLoc Loc, MCStreamer &Out) const;
  bool parseRegisterName(MCRegister &RegNo, SMLoc Loc, StringRef RegisterName);
  ParseStatus parseRegister(MCRegister &RegNo, bool WithSizeSuffix = false);

  // Parser functions.
  void eatComma();

  bool isExpr();
  ParseStatus parseImm(OperandVector &Operands);
  ParseStatus parseBitfieldMemOp(OperandVector &Operands);
  ParseStatus parseBitfieldMixedMemOp(OperandVector &Operands);
  ParseStatus parseBitfieldMixedRegOp(OperandVector &Operands);
  ParseStatus parseBitfieldStaticMemOp(OperandVector &Operands);
  ParseStatus parseBitfieldStaticIndirectMemOp(OperandVector &Operands);
  ParseStatus parseBitfieldAbsMemOp(OperandVector &Operands);
  ParseStatus parseBitfieldStaticRegOp(OperandVector &Operands);
  ParseStatus parseDRegPair(OperandVector &Operands);
  ParseStatus parseMemOp(OperandVector &Operands);
  ParseStatus parseSunMemOp(OperandVector &Operands);
  ParseStatus parseRegOrMoveMask(OperandVector &Operands);
  ParseStatus parseFPMoveMask(OperandVector &Operands);
  ParseStatus parseFPUControlMask(OperandVector &Operands);
  ParseStatus parseFPURegisterMask(OperandVector &Operands,
                                   bool ControlRegisters);

public:
  M68kAsmParser(const MCSubtargetInfo &STI, MCAsmParser &Parser,
                const MCInstrInfo &MII)
      : MCTargetAsmParser(STI, MII), Parser(Parser) {
    MCAsmParserExtension::Initialize(Parser);
    MRI = getContext().getRegisterInfo();

    setAvailableFeatures(ComputeAvailableFeatures(STI.getFeatureBits()));
  }

  unsigned validateTargetOperandClass(MCParsedAsmOperand &Op,
                                      unsigned Kind) override;
  bool parseRegister(MCRegister &Reg, SMLoc &StartLoc, SMLoc &EndLoc) override;
  ParseStatus tryParseRegister(MCRegister &Reg, SMLoc &StartLoc,
                               SMLoc &EndLoc) override;
  bool parseInstruction(ParseInstructionInfo &Info, StringRef Name,
                        SMLoc NameLoc, OperandVector &Operands) override;
  ParseStatus parseDirective(AsmToken DirectiveID) override;
  bool matchAndEmitInstruction(SMLoc IDLoc, unsigned &Opcode,
                               OperandVector &Operands, MCStreamer &Out,
                               uint64_t &ErrorInfo,
                               bool MatchingInlineAsm) override;
};

struct M68kMemOp {
  enum class Kind {
    Addr,
    AddrShort,
    AddrLong,
    RegMask,
    Reg,
    RegIndirect,
    RegPostIncrement,
    RegPreDecrement,
    RegPair,
    RegIndirectDisplacement,
    RegIndirectDisplacementIndex,
  };

  // These variables are used for the following forms:
  // Addr: (OuterDisp)
  // RegMask: RegMask (as register mask)
  // Reg: %OuterReg
  // RegIndirect: (%OuterReg)
  // RegPostIncrement: (%OuterReg)+
  // RegPreDecrement: -(%OuterReg)
  // RegIndirectDisplacement: OuterDisp(%OuterReg)
  // RegIndirectDisplacementIndex:
  //   OuterDisp(%OuterReg, %InnerReg * Scale, InnerDisp)

  Kind Op;
  MCRegister OuterReg;
  MCRegister InnerReg;
  const MCExpr *OuterDisp;
  const MCExpr *InnerDisp;
  uint8_t Scale : 4;
  uint8_t IndexLong : 1;
  uint8_t DispSize : 6;
  const MCExpr *Expr;
  uint16_t RegMask;
  uint8_t IsLiteralMask : 1;
  uint8_t AtLeast68020 : 1;
  uint8_t SunSyntax : 1;

  M68kMemOp() : IsLiteralMask(false) {}
  M68kMemOp(Kind Op) : Op(Op), IsLiteralMask(false) {}

  void print(raw_ostream &OS) const;
};

struct M68kBitfieldMemOp {
  MCRegister BaseReg;
  MCRegister OffsetReg;
  MCRegister WidthReg;
};

struct M68kBitfieldMixedMemOp {
  MCRegister BaseReg;
  MCRegister OffsetReg;
  uint8_t EncodedWidth;
};

struct M68kBitfieldMixedRegOp {
  MCRegister Reg;
  MCRegister OffsetReg;
  uint8_t EncodedWidth;
};

struct M68kBitfieldStaticMemOp {
  MCRegister BaseReg;
  const MCExpr *DispExpr;
  int64_t Disp = 0;
  uint8_t Offset;
  uint8_t EncodedWidth;
};

struct M68kBitfieldStaticIndirectMemOp {
  MCRegister BaseReg;
  uint8_t Offset;
  uint8_t EncodedWidth;
};

struct M68kBitfieldStaticRegOp {
  MCRegister Reg;
  uint8_t Offset;
  uint8_t EncodedWidth;
};

struct M68kBitfieldAbsMemOp {
  const MCExpr *Addr;
  uint8_t Offset;
  uint8_t EncodedWidth;
};

/// An parsed M68k assembly operand.
class M68kOperand : public MCParsedAsmOperand {
  typedef MCParsedAsmOperand Base;

  enum class KindTy {
    Invalid,
    Token,
    Imm,
    MemOp,
    BitfieldMem,
    BitfieldMixedMem,
    BitfieldMixedReg,
    BitfieldStaticMem,
    BitfieldStaticIndirectMem,
    BitfieldAbsMem,
    BitfieldStaticReg,
  };

  KindTy Kind;
  SMLoc Start, End;
  union {
    StringRef Token;
    const MCExpr *Expr;
    M68kMemOp MemOp;
    M68kBitfieldMemOp BitfieldMemOp;
    M68kBitfieldMixedMemOp BitfieldMixedMemOp;
    M68kBitfieldMixedRegOp BitfieldMixedRegOp;
    M68kBitfieldStaticMemOp BitfieldStaticMemOp;
    M68kBitfieldStaticIndirectMemOp BitfieldStaticIndirectMemOp;
    M68kBitfieldAbsMemOp BitfieldAbsMemOp;
    M68kBitfieldStaticRegOp BitfieldStaticRegOp;
  };

  template <unsigned N> bool isAddrN() const;

public:
  M68kOperand(KindTy Kind, SMLoc Start, SMLoc End)
      : Base(), Kind(Kind), Start(Start), End(End) {}

  SMLoc getStartLoc() const override { return Start; }
  SMLoc getEndLoc() const override { return End; }

  void print(raw_ostream &OS, const MCAsmInfo &MAI) const override;

  bool isMem() const override { return false; }
  bool isMemOp() const { return Kind == KindTy::MemOp; }
  bool isBitfieldMem() const { return Kind == KindTy::BitfieldMem; }
  bool isBitfieldMixedMem() const {
    return Kind == KindTy::BitfieldMixedMem;
  }
  bool isBitfieldMixedReg() const {
    return Kind == KindTy::BitfieldMixedReg;
  }
  bool isBitfieldStaticMem() const {
    return Kind == KindTy::BitfieldStaticMem;
  }
  bool isBitfieldStaticIndirectMem() const {
    return Kind == KindTy::BitfieldStaticIndirectMem;
  }
  bool isBitfieldAbsMem() const { return Kind == KindTy::BitfieldAbsMem; }
  bool isBitfieldStaticReg() const {
    return Kind == KindTy::BitfieldStaticReg;
  }

  static void addExpr(MCInst &Inst, const MCExpr *Expr);

  // Reg
  bool isReg() const override;
  bool isGeneralReg() const;
  bool isSRReg() const;
  bool isCCRReg() const;
  bool isAReg() const;
  bool isDReg() const;
  bool isFPDReg() const;
  bool isFPCReg() const;
  bool isMOVECControlReg() const;
  bool isUSPReg() const;
  MCRegister getReg() const override;
  void addRegOperands(MCInst &Inst, unsigned N) const;
  bool isDRegPair() const;
  void addDRegPairOperands(MCInst &Inst, unsigned N) const;
  void addBitfieldMemOperands(MCInst &Inst, unsigned N) const;
  void addBitfieldMixedMemOperands(MCInst &Inst, unsigned N) const;
  void addBitfieldMixedRegOperands(MCInst &Inst, unsigned N) const;
  void addBitfieldStaticMemOperands(MCInst &Inst, unsigned N) const;
  void addBitfieldStaticIndirectMemOperands(MCInst &Inst, unsigned N) const;
  void addBitfieldAbsMemOperands(MCInst &Inst, unsigned N) const;
  void addBitfieldStaticRegOperands(MCInst &Inst, unsigned N) const;

  static std::unique_ptr<M68kOperand> createMemOp(M68kMemOp MemOp, SMLoc Start,
                                                  SMLoc End);
  static std::unique_ptr<M68kOperand>
  createBitfieldMemOp(M68kBitfieldMemOp BitfieldMemOp, SMLoc Start, SMLoc End);
  static std::unique_ptr<M68kOperand> createBitfieldMixedMemOp(
      M68kBitfieldMixedMemOp BitfieldMixedMemOp, SMLoc Start, SMLoc End);
  static std::unique_ptr<M68kOperand> createBitfieldMixedRegOp(
      M68kBitfieldMixedRegOp BitfieldMixedRegOp, SMLoc Start, SMLoc End);
  static std::unique_ptr<M68kOperand> createBitfieldStaticMemOp(
      M68kBitfieldStaticMemOp BitfieldStaticMemOp, SMLoc Start, SMLoc End);
  static std::unique_ptr<M68kOperand> createBitfieldStaticIndirectMemOp(
      M68kBitfieldStaticIndirectMemOp BitfieldStaticIndirectMemOp,
      SMLoc Start, SMLoc End);
  static std::unique_ptr<M68kOperand> createBitfieldAbsMemOp(
      M68kBitfieldAbsMemOp BitfieldAbsMemOp, SMLoc Start, SMLoc End);
  static std::unique_ptr<M68kOperand> createBitfieldStaticRegOp(
      M68kBitfieldStaticRegOp BitfieldStaticRegOp, SMLoc Start, SMLoc End);

  // Token
  bool isToken() const override;
  StringRef getToken() const;
  static std::unique_ptr<M68kOperand> createToken(StringRef Token, SMLoc Start,
                                                  SMLoc End);

  // Imm
  bool isImm() const override;
  bool isFPImm32() const;
  bool isLogicalImm8() const;
  bool isLogicalImm16() const;
  bool isLogicalImm32() const;
  bool isQuickImm() const;
  bool isShiftCount() const;
  void addImmOperands(MCInst &Inst, unsigned N) const;

  static std::unique_ptr<M68kOperand> createImm(const MCExpr *Expr, SMLoc Start,
                                                SMLoc End);

  // Imm for TRAP instruction
  bool isTrapImm() const;
  // Imm for BKPT instruction
  bool isBkptImm() const;

  // MoveMask
  bool isMoveMask() const;
  void addMoveMaskOperands(MCInst &Inst, unsigned N) const;

  // Floating-point register masks.
  bool isFPMoveMask() const;
  void addFPMoveMaskOperands(MCInst &Inst, unsigned N) const;
  bool isFPUControlMask() const;
  void addFPUControlMaskOperands(MCInst &Inst, unsigned N) const;

  // Addr
  bool isAddr() const;
  bool isUnqualifiedAddr() const;
  bool isAddr8() const { return isAddrN<8>(); }
  bool isAddr16() const { return isAddrN<16>(); }
  bool isAddr32() const { return isAddrN<32>(); }
  void addAddrOperands(MCInst &Inst, unsigned N) const;
  bool isDivPairAbsW() const;
  bool isDivPairAbsL() const;
  bool isMulLongAbsW() const;
  bool isMulLongAbsL() const;

  // ARI
  bool isARI() const;
  void addARIOperands(MCInst &Inst, unsigned N) const;

  // ARID
  bool isARID() const;
  void addARIDOperands(MCInst &Inst, unsigned N) const;

  // ARII
  bool isARII() const;
  void addARIIOperands(MCInst &Inst, unsigned N) const;

  // ARIPD
  bool isARIPD() const;
  void addARIPDOperands(MCInst &Inst, unsigned N) const;

  // ARIPI
  bool isARIPI() const;
  void addARIPIOperands(MCInst &Inst, unsigned N) const;

  // PCD
  bool isPCD() const;
  void addPCDOperands(MCInst &Inst, unsigned N) const;
  bool isDivPairPCD() const;

  // PCI
  bool isPCI() const;
  bool isJMPPCIBrief() const;
  bool isJMPPCIBriefW() const;
  void addPCIScaledOperands(MCInst &Inst, unsigned N) const;
  void addPCIOperands(MCInst &Inst, unsigned N) const;

  // PCIBD
  bool isPCIBD() const;
  bool isPCIBD32() const;
  bool isGNUGOTPC() const;
  bool isPCIBD16() const;
  bool isPCIBD32W() const;
  bool isPCIBD16W() const;
  bool isPCIBD32L() const;
  bool isPCIBD16L() const;
  bool isDivPairPCIndexW() const;
  bool isDivPairPCIndexL() const;
  bool isJMPPCIFull32() const;
  bool isJMPPCIFull16() const;
  void addPCIBDOperands(MCInst &Inst, unsigned N) const;
};

} // end anonymous namespace.

extern "C" LLVM_EXTERNAL_VISIBILITY void LLVMInitializeM68kAsmParser() {
  RegisterMCAsmParser<M68kAsmParser> X(getTheM68kTarget());
}

#define GET_REGISTER_MATCHER
#define GET_MATCHER_IMPLEMENTATION
#include "M68kGenAsmMatcher.inc"

static inline unsigned getRegisterByIndex(unsigned RegisterIndex) {
  static unsigned RegistersByIndex[] = {
      M68k::D0,  M68k::D1,  M68k::D2,  M68k::D3,  M68k::D4,  M68k::D5,
      M68k::D6,  M68k::D7,  M68k::A0,  M68k::A1,  M68k::A2,  M68k::A3,
      M68k::A4,  M68k::A5,  M68k::A6,  M68k::SP,  M68k::FP0, M68k::FP1,
      M68k::FP2, M68k::FP3, M68k::FP4, M68k::FP5, M68k::FP6, M68k::FP7};
  assert(RegisterIndex <=
         sizeof(RegistersByIndex) / sizeof(RegistersByIndex[0]));
  return RegistersByIndex[RegisterIndex];
}

static inline unsigned getRegisterIndex(unsigned Register) {
  if (Register >= M68k::D0 && Register <= M68k::D7)
    return Register - M68k::D0;
  if (Register >= M68k::A0 && Register <= M68k::A6)
    return Register - M68k::A0 + 8;
  if (Register >= M68k::FP0 && Register <= M68k::FP7)
    return Register - M68k::FP0 + 16;

  switch (Register) {
  case M68k::SP:
    // SP is sadly not contiguous with the rest of the An registers
    return 15;

  // We don't care about the indices of these registers.
  case M68k::PC:
  case M68k::CCR:
  case M68k::SR:
  case M68k::SFC:
  case M68k::DFC:
  case M68k::CACR:
  case M68k::VBR:
  case M68k::MSP:
  case M68k::USP:
  case M68k::FPC:
  case M68k::FPS:
  case M68k::FPIAR:
    return UINT_MAX;

  default:
    llvm_unreachable("unexpected register number");
  }
}

void M68kMemOp::print(raw_ostream &OS) const {
  switch (Op) {
  case Kind::Addr:
    OS << OuterDisp;
    break;
  case Kind::AddrShort:
    OS << OuterDisp << ":w";
    break;
  case Kind::AddrLong:
    OS << OuterDisp << ":l";
    break;
  case Kind::RegMask:
    OS << "RegMask(" << format("%04x", RegMask) << ")";
    break;
  case Kind::Reg:
    OS << '%' << OuterReg;
    break;
  case Kind::RegIndirect:
    OS << "(%" << OuterReg << ')';
    break;
  case Kind::RegPostIncrement:
    OS << "(%" << OuterReg << ")+";
    break;
  case Kind::RegPreDecrement:
    OS << "-(%" << OuterReg << ")";
    break;
  case Kind::RegPair:
    OS << '%' << OuterReg << ":%" << InnerReg;
    break;
  case Kind::RegIndirectDisplacement:
    OS << OuterDisp;
    if (DispSize)
      OS << ':' << (DispSize == 8 ? 'b' : DispSize == 16 ? 'w' : 'l');
    OS << "(%" << OuterReg << ")";
    break;
  case Kind::RegIndirectDisplacementIndex:
    OS << OuterDisp;
    if (DispSize)
      OS << ':' << (DispSize == 8 ? 'b' : DispSize == 16 ? 'w' : 'l');
    OS << "(%" << OuterReg << ", " << InnerReg << ", " << InnerDisp << ")";
    break;
  }
}

void M68kOperand::addExpr(MCInst &Inst, const MCExpr *Expr) {
  if (auto Const = dyn_cast<MCConstantExpr>(Expr)) {
    Inst.addOperand(MCOperand::createImm(Const->getValue()));
    return;
  }

  Inst.addOperand(MCOperand::createExpr(Expr));
}

// Reg
bool M68kOperand::isReg() const {
  return Kind == KindTy::MemOp && MemOp.Op == M68kMemOp::Kind::Reg;
}

MCRegister M68kOperand::getReg() const {
  assert(isReg());
  return MemOp.OuterReg;
}

void M68kOperand::addRegOperands(MCInst &Inst, unsigned N) const {
  assert(isReg() && "wrong operand kind");
  assert((N == 1) && "can only handle one register operand");

  Inst.addOperand(MCOperand::createReg(getReg()));
}

bool M68kOperand::isDRegPair() const {
  return isMemOp() && MemOp.Op == M68kMemOp::Kind::RegPair;
}

void M68kOperand::addDRegPairOperands(MCInst &Inst, unsigned N) const {
  assert(isDRegPair() && "wrong operand kind");
  assert((N == 2) && "a data-register pair has two register operands");
  Inst.addOperand(MCOperand::createReg(MemOp.OuterReg));
  Inst.addOperand(MCOperand::createReg(MemOp.InnerReg));
}

void M68kOperand::addBitfieldMemOperands(MCInst &Inst, unsigned N) const {
  assert(isBitfieldMem() && "wrong operand kind");
  assert((N == 3) && "a bit-field operand has base, offset, and width regs");
  Inst.addOperand(MCOperand::createReg(BitfieldMemOp.BaseReg));
  Inst.addOperand(MCOperand::createReg(BitfieldMemOp.OffsetReg));
  Inst.addOperand(MCOperand::createReg(BitfieldMemOp.WidthReg));
}

void M68kOperand::addBitfieldMixedMemOperands(MCInst &Inst, unsigned N) const {
  assert(isBitfieldMixedMem() && "wrong operand kind");
  assert((N == 3) && "a mixed bit-field operand has base, offset, and width");
  Inst.addOperand(MCOperand::createReg(BitfieldMixedMemOp.BaseReg));
  Inst.addOperand(MCOperand::createReg(BitfieldMixedMemOp.OffsetReg));
  Inst.addOperand(MCOperand::createImm(BitfieldMixedMemOp.EncodedWidth));
}

void M68kOperand::addBitfieldMixedRegOperands(MCInst &Inst, unsigned N) const {
  assert(isBitfieldMixedReg() && "wrong operand kind");
  assert((N == 3) && "a mixed register bit-field has three operands");
  Inst.addOperand(MCOperand::createReg(BitfieldMixedRegOp.Reg));
  Inst.addOperand(MCOperand::createReg(BitfieldMixedRegOp.OffsetReg));
  Inst.addOperand(MCOperand::createImm(BitfieldMixedRegOp.EncodedWidth));
}

void M68kOperand::addBitfieldStaticMemOperands(MCInst &Inst, unsigned N) const {
  assert(isBitfieldStaticMem() && "wrong operand kind");
  assert((N == 4) &&
         "a static bit-field operand has base, offset, width, and displacement");
  Inst.addOperand(MCOperand::createReg(BitfieldStaticMemOp.BaseReg));
  Inst.addOperand(MCOperand::createImm(BitfieldStaticMemOp.Offset));
  Inst.addOperand(MCOperand::createImm(BitfieldStaticMemOp.EncodedWidth));
  if (BitfieldStaticMemOp.DispExpr)
    addExpr(Inst, BitfieldStaticMemOp.DispExpr);
  else
    Inst.addOperand(MCOperand::createImm(BitfieldStaticMemOp.Disp));
}

void M68kOperand::addBitfieldStaticIndirectMemOperands(MCInst &Inst,
                                                        unsigned N) const {
  assert(isBitfieldStaticIndirectMem() && "wrong operand kind");
  assert((N == 3) &&
         "a static indirect bit-field has base, offset, and width");
  Inst.addOperand(MCOperand::createReg(BitfieldStaticIndirectMemOp.BaseReg));
  Inst.addOperand(MCOperand::createImm(BitfieldStaticIndirectMemOp.Offset));
  Inst.addOperand(
      MCOperand::createImm(BitfieldStaticIndirectMemOp.EncodedWidth));
}

void M68kOperand::addBitfieldAbsMemOperands(MCInst &Inst, unsigned N) const {
  assert(isBitfieldAbsMem() && "wrong operand kind");
  assert((N == 3) &&
         "an absolute bit-field operand has address, offset, and width");
  addExpr(Inst, BitfieldAbsMemOp.Addr);
  Inst.addOperand(MCOperand::createImm(BitfieldAbsMemOp.Offset));
  Inst.addOperand(MCOperand::createImm(BitfieldAbsMemOp.EncodedWidth));
}

void M68kOperand::addBitfieldStaticRegOperands(MCInst &Inst, unsigned N) const {
  assert(isBitfieldStaticReg() && "wrong operand kind");
  assert((N == 3) &&
         "a static register bit-field has a source, offset, and width");
  Inst.addOperand(MCOperand::createReg(BitfieldStaticRegOp.Reg));
  Inst.addOperand(MCOperand::createImm(BitfieldStaticRegOp.Offset));
  Inst.addOperand(MCOperand::createImm(BitfieldStaticRegOp.EncodedWidth));
}

std::unique_ptr<M68kOperand> M68kOperand::createMemOp(M68kMemOp MemOp,
                                                      SMLoc Start, SMLoc End) {
  if ((MemOp.Op == M68kMemOp::Kind::RegIndirectDisplacement ||
       MemOp.Op == M68kMemOp::Kind::RegIndirectDisplacementIndex) &&
      MemOp.OuterDisp && MemOp.DispSize == 0) {
    MCValue Value;
    if (MemOp.OuterDisp->evaluateAsRelocatable(Value, nullptr)) {
      auto Spec = Value.getSpecifier();
      if (Spec == M68k::S_GNU_GOT_W)
        MemOp.DispSize = 16;
      else if (Spec == M68k::S_GNU_GOT_L ||
               (Spec == M68k::S_GNU_GOT && MemOp.AtLeast68020))
        MemOp.DispSize = 32;
    }
  }
  auto Op = std::make_unique<M68kOperand>(KindTy::MemOp, Start, End);
  Op->MemOp = MemOp;
  return Op;
}

std::unique_ptr<M68kOperand>
M68kOperand::createBitfieldMemOp(M68kBitfieldMemOp BitfieldMemOp, SMLoc Start,
                                 SMLoc End) {
  auto Op = std::make_unique<M68kOperand>(KindTy::BitfieldMem, Start, End);
  Op->BitfieldMemOp = BitfieldMemOp;
  return Op;
}

std::unique_ptr<M68kOperand> M68kOperand::createBitfieldMixedMemOp(
    M68kBitfieldMixedMemOp BitfieldMixedMemOp, SMLoc Start, SMLoc End) {
  auto Op = std::make_unique<M68kOperand>(KindTy::BitfieldMixedMem, Start, End);
  Op->BitfieldMixedMemOp = BitfieldMixedMemOp;
  return Op;
}

std::unique_ptr<M68kOperand> M68kOperand::createBitfieldMixedRegOp(
    M68kBitfieldMixedRegOp BitfieldMixedRegOp, SMLoc Start, SMLoc End) {
  auto Op = std::make_unique<M68kOperand>(KindTy::BitfieldMixedReg, Start, End);
  Op->BitfieldMixedRegOp = BitfieldMixedRegOp;
  return Op;
}

std::unique_ptr<M68kOperand> M68kOperand::createBitfieldStaticMemOp(
    M68kBitfieldStaticMemOp BitfieldStaticMemOp, SMLoc Start, SMLoc End) {
  auto Op = std::make_unique<M68kOperand>(KindTy::BitfieldStaticMem, Start, End);
  Op->BitfieldStaticMemOp = BitfieldStaticMemOp;
  return Op;
}

std::unique_ptr<M68kOperand> M68kOperand::createBitfieldStaticIndirectMemOp(
    M68kBitfieldStaticIndirectMemOp BitfieldStaticIndirectMemOp, SMLoc Start,
    SMLoc End) {
  auto Op =
      std::make_unique<M68kOperand>(KindTy::BitfieldStaticIndirectMem, Start,
                                    End);
  Op->BitfieldStaticIndirectMemOp = BitfieldStaticIndirectMemOp;
  return Op;
}

std::unique_ptr<M68kOperand> M68kOperand::createBitfieldAbsMemOp(
    M68kBitfieldAbsMemOp BitfieldAbsMemOp, SMLoc Start, SMLoc End) {
  auto Op = std::make_unique<M68kOperand>(KindTy::BitfieldAbsMem, Start, End);
  Op->BitfieldAbsMemOp = BitfieldAbsMemOp;
  return Op;
}

std::unique_ptr<M68kOperand> M68kOperand::createBitfieldStaticRegOp(
    M68kBitfieldStaticRegOp BitfieldStaticRegOp, SMLoc Start, SMLoc End) {
  auto Op = std::make_unique<M68kOperand>(KindTy::BitfieldStaticReg, Start, End);
  Op->BitfieldStaticRegOp = BitfieldStaticRegOp;
  return Op;
}

// Token
bool M68kOperand::isToken() const { return Kind == KindTy::Token; }
StringRef M68kOperand::getToken() const {
  assert(isToken());
  return Token;
}

std::unique_ptr<M68kOperand> M68kOperand::createToken(StringRef Token,
                                                      SMLoc Start, SMLoc End) {
  auto Op = std::make_unique<M68kOperand>(KindTy::Token, Start, End);
  Op->Token = Token;
  return Op;
}

// Imm
bool M68kOperand::isImm() const { return Kind == KindTy::Imm; }
bool M68kOperand::isFPImm32() const {
  if (!isImm())
    return false;

  int64_t Value;
  if (!Expr->evaluateAsAbsolute(Value))
    return true;

  return isInt<32>(Value) || isUInt<32>(Value);
}
bool M68kOperand::isLogicalImm8() const {
  if (!isImm())
    return false;

  int64_t Value;
  if (!Expr->evaluateAsAbsolute(Value))
    return true;

  return isInt<8>(Value) || isUInt<8>(Value);
}
bool M68kOperand::isLogicalImm16() const {
  if (!isImm())
    return false;

  int64_t Value;
  if (!Expr->evaluateAsAbsolute(Value))
    return true;

  return isInt<16>(Value) || isUInt<16>(Value);
}
bool M68kOperand::isLogicalImm32() const {
  if (!isImm())
    return false;

  int64_t Value;
  if (!Expr->evaluateAsAbsolute(Value))
    return true;

  return isInt<32>(Value) || isUInt<32>(Value);
}
bool M68kOperand::isQuickImm() const {
  int64_t Value;
  return isImm() && Expr->evaluateAsAbsolute(Value) && Value >= 1 && Value <= 8;
}
bool M68kOperand::isShiftCount() const {
  int64_t Value;
  return isImm() && Expr->evaluateAsAbsolute(Value) && Value >= 1 &&
         Value <= 8;
}
void M68kOperand::addImmOperands(MCInst &Inst, unsigned N) const {
  assert(isImm() && "wrong operand kind");
  assert((N == 1) && "can only handle one register operand");

  M68kOperand::addExpr(Inst, Expr);
}

std::unique_ptr<M68kOperand> M68kOperand::createImm(const MCExpr *Expr,
                                                    SMLoc Start, SMLoc End) {
  auto Op = std::make_unique<M68kOperand>(KindTy::Imm, Start, End);
  Op->Expr = Expr;
  return Op;
}

bool M68kOperand::isTrapImm() const {
  int64_t Value;
  if (!isImm() || !Expr->evaluateAsAbsolute(Value))
    return false;

  return isUInt<4>(Value);
}

bool M68kOperand::isBkptImm() const {
  int64_t Value;
  if (!isImm() || !Expr->evaluateAsAbsolute(Value))
    return false;

  return isUInt<3>(Value);
}

// MoveMask
bool M68kOperand::isMoveMask() const {
  if (!isMemOp())
    return false;

  if (MemOp.Op == M68kMemOp::Kind::RegMask)
    return true;

  if (MemOp.Op != M68kMemOp::Kind::Reg || !isGeneralReg())
    return false;

  // Only regular address / data registers are allowed to be used
  // in register masks.
  return getRegisterIndex(MemOp.OuterReg) < 16;
}

void M68kOperand::addMoveMaskOperands(MCInst &Inst, unsigned N) const {
  assert(isMoveMask() && "wrong operand kind");
  assert((N == 1) && "can only handle one immediate operand");

  uint16_t MoveMask = MemOp.RegMask;
  if (MemOp.Op == M68kMemOp::Kind::Reg)
    MoveMask = 1 << getRegisterIndex(MemOp.OuterReg);

  // The inverse encoder reverses logical register lists for predecrement
  // modes. A literal mask already uses physical extension-word bit order, so
  // tag it for the encoder to preserve its bits unchanged.
  int64_t EncodedMask = MoveMask;
  if (MemOp.IsLiteralMask)
    EncodedMask |= M68k::MoveMaskLiteralMarker;
  Inst.addOperand(MCOperand::createImm(EncodedMask));
}

bool M68kOperand::isFPMoveMask() const {
  return isMemOp() && MemOp.Op == M68kMemOp::Kind::RegMask &&
         (MemOp.RegMask & ~0xffU) == 0;
}

void M68kOperand::addFPMoveMaskOperands(MCInst &Inst, unsigned N) const {
  assert(isFPMoveMask() && "wrong operand kind");
  assert(N == 1 && "can only handle one immediate operand");
  Inst.addOperand(MCOperand::createImm(MemOp.RegMask));
}

bool M68kOperand::isFPUControlMask() const {
  return isMemOp() && MemOp.Op == M68kMemOp::Kind::RegMask &&
         (MemOp.RegMask & ~0x7U) == 0;
}

void M68kOperand::addFPUControlMaskOperands(MCInst &Inst, unsigned N) const {
  assert(isFPUControlMask() && "wrong operand kind");
  assert(N == 1 && "can only handle one immediate operand");
  Inst.addOperand(MCOperand::createImm(MemOp.RegMask));
}

// Addr
bool M68kOperand::isAddr() const {
  return isMemOp() && MemOp.Op == M68kMemOp::Kind::Addr;
}
bool M68kOperand::isUnqualifiedAddr() const {
  return isAddr() && MemOp.DispSize == 0;
}
// TODO: Maybe we can also store the size of OuterDisp
// in Size?
template <unsigned N> bool M68kOperand::isAddrN() const {
  if (isAddr()) {
    int64_t Res;
    if (MemOp.OuterDisp->evaluateAsAbsolute(Res))
      return isInt<N>(Res);
    return true;
  }
  return false;
}
void M68kOperand::addAddrOperands(MCInst &Inst, unsigned N) const {
  M68kOperand::addExpr(Inst, MemOp.OuterDisp);
}

bool M68kOperand::isDivPairAbsW() const {
  if (!isMemOp() || MemOp.Op != M68kMemOp::Kind::AddrShort)
    return false;

  int64_t Value;
  return !MemOp.OuterDisp->evaluateAsAbsolute(Value) || isInt<16>(Value) ||
         isUInt<16>(Value);
}

bool M68kOperand::isDivPairAbsL() const {
  if (!isMemOp() || MemOp.Op != M68kMemOp::Kind::AddrLong)
    return false;

  int64_t Value;
  return !MemOp.OuterDisp->evaluateAsAbsolute(Value) || isInt<32>(Value) ||
         isUInt<32>(Value);
}

bool M68kOperand::isMulLongAbsW() const {
  if (!isMemOp())
    return false;

  int64_t Value;
  if (MemOp.Op == M68kMemOp::Kind::AddrShort)
    return !MemOp.OuterDisp->evaluateAsAbsolute(Value) || isInt<16>(Value) ||
           isUInt<16>(Value);

  // Keep short constants compact, but never bind an unresolved symbol to a
  // relocation that can only represent a 16-bit address.
  return MemOp.Op == M68kMemOp::Kind::Addr &&
         MemOp.OuterDisp->evaluateAsAbsolute(Value) &&
         isInt<16>(Value);
}

bool M68kOperand::isMulLongAbsL() const {
  if (!isMemOp())
    return false;

  int64_t Value;
  if (MemOp.Op == M68kMemOp::Kind::AddrLong)
    return !MemOp.OuterDisp->evaluateAsAbsolute(Value) || isInt<32>(Value) ||
           isUInt<32>(Value);

  // Long is the safe default for an unqualified unresolved absolute symbol.
  if (MemOp.Op != M68kMemOp::Kind::Addr)
    return false;
  if (!MemOp.OuterDisp->evaluateAsAbsolute(Value))
    return true;
  return !isInt<16>(Value) && (isInt<32>(Value) || isUInt<32>(Value));
}

// ARI
bool M68kOperand::isARI() const {
  return isMemOp() && MemOp.Op == M68kMemOp::Kind::RegIndirect &&
         M68k::AR32RegClass.contains(MemOp.OuterReg);
}
void M68kOperand::addARIOperands(MCInst &Inst, unsigned N) const {
  Inst.addOperand(MCOperand::createReg(MemOp.OuterReg));
}

static bool hasTargetSpecifier(const MCExpr *Expr) {
  MCValue Value;
  return Expr->evaluateAsRelocatable(Value, nullptr) &&
         Value.getSpecifier() != M68k::S_None;
}

static unsigned getARIIBaseDispSize(const M68kMemOp &MemOp) {
  if (MemOp.DispSize)
    return MemOp.DispSize;

  // Target-modified expressions such as @GOTOFF have established
  // relocation widths that must not be widened by the full-format default.
  if (hasTargetSpecifier(MemOp.OuterDisp))
    return 8;

  int64_t Value;
  if (!MemOp.OuterDisp->evaluateAsAbsolute(Value))
    return 32;
  if (isInt<8>(Value))
    return 8;
  if (isInt<16>(Value))
    return 16;
  return 32;
}

// ARID
bool M68kOperand::isARID() const {
  if (!isMemOp() || MemOp.Op != M68kMemOp::Kind::RegIndirectDisplacement ||
      !M68k::AR32RegClass.contains(MemOp.OuterReg) ||
      (MemOp.DispSize != 0 && MemOp.DispSize != 16))
    return false;

  int64_t Value;
  if (MemOp.OuterDisp->evaluateAsAbsolute(Value))
    return isInt<16>(Value);

  // An explicit :w keeps relocatable operands in the legacy displacement
  // form. With no width suffix, 68020+ uses the full form for an unresolved
  // plain symbol instead of assuming that its eventual value fits in 16 bits.
  // Target-modified relocations retain their established relocation width.
  return MemOp.DispSize == 16 || !MemOp.AtLeast68020 ||
         hasTargetSpecifier(MemOp.OuterDisp);
}
void M68kOperand::addARIDOperands(MCInst &Inst, unsigned N) const {
  M68kOperand::addExpr(Inst, MemOp.OuterDisp);
  Inst.addOperand(MCOperand::createReg(MemOp.OuterReg));
}

// ARII
bool M68kOperand::isARII() const {
  if (!isMemOp() || !M68k::AR32RegClass.contains(MemOp.OuterReg))
    return false;

  if (MemOp.Op == M68kMemOp::Kind::RegIndirectDisplacementIndex) {
    if (!MemOp.InnerReg.isValid())
      return false;

    unsigned DispSize = getARIIBaseDispSize(MemOp);
    int64_t Value;
    bool IsAbsolute = MemOp.OuterDisp->evaluateAsAbsolute(Value);
    if (DispSize == 8)
      return !IsAbsolute || isInt<8>(Value);

    // Full-format indexed EAs require a 68020 or later. Validate constants
    // before selecting their variable-width base displacement field.
    if (!MemOp.AtLeast68020)
      return false;
    if (!IsAbsolute)
      return DispSize == 16 || DispSize == 32;
    if (DispSize == 16)
      return isInt<16>(Value);
    return DispSize == 32 && (isInt<32>(Value) || isUInt<32>(Value));
  }

  // Reuse the indexed-EA opcode family for a 68020 full-format EA with the
  // index suppressed. Keep default-width displacements compact when signed
  // 16-bit encoding is sufficient; unresolved default-width symbols require
  // the full form on 68020 and later so their relocation cannot be truncated.
  if (MemOp.Op != M68kMemOp::Kind::RegIndirectDisplacement ||
      (MemOp.DispSize != 0 && MemOp.DispSize != 32))
    return false;

  // Index-suppressed full-format EAs are also a 68020+ feature. The brief
  // indexed path above remains available on the 68000 family.
  if (!MemOp.AtLeast68020)
    return false;

  int64_t Value;
  if (MemOp.OuterDisp->evaluateAsAbsolute(Value)) {
    if (MemOp.DispSize == 0 && isInt<16>(Value))
      return false;
    return isInt<32>(Value) || isUInt<32>(Value);
  }
  return MemOp.DispSize == 32 || !hasTargetSpecifier(MemOp.OuterDisp);
}
void M68kOperand::addARIIOperands(MCInst &Inst, unsigned N) const {
  M68kOperand::addExpr(Inst, MemOp.OuterDisp);
  Inst.addOperand(MCOperand::createReg(MemOp.OuterReg));
  Inst.addOperand(MCOperand::createReg(MemOp.InnerReg));
  Inst.addOperand(
      MCOperand::createImm(MemOp.InnerReg.isValid() ? MemOp.Scale : 1));
  int64_t IndexSize = MemOp.InnerReg.isValid() ? MemOp.IndexLong : false;
  if (MemOp.Op == M68kMemOp::Kind::RegIndirectDisplacementIndex) {
    unsigned DispSize = getARIIBaseDispSize(MemOp);
    if (DispSize == 16)
      IndexSize |= M68k::ARIIBaseDispSizeWord;
    else if (DispSize == 32)
      IndexSize |= M68k::ARIIBaseDispSizeLong;
  }
  Inst.addOperand(MCOperand::createImm(IndexSize));
}

static bool hasFullARIDisplacement(const MCInst &Inst) {
  for (unsigned I = 0; I + 4 < Inst.getNumOperands(); ++I) {
    const MCOperand &Disp = Inst.getOperand(I);
    const MCOperand &Base = Inst.getOperand(I + 1);
    const MCOperand &Index = Inst.getOperand(I + 2);
    const MCOperand &Scale = Inst.getOperand(I + 3);
    const MCOperand &IndexSize = Inst.getOperand(I + 4);
    if ((!Disp.isImm() && !Disp.isExpr()) || !Base.isReg() ||
        !M68k::AR32RegClass.contains(Base.getReg()) || !Index.isReg() ||
        Index.getReg().isValid() || !Scale.isImm() || Scale.getImm() != 1 ||
        !IndexSize.isImm() || IndexSize.getImm() != 0)
      continue;
    return true;
  }
  return false;
}

// ARIPD
bool M68kOperand::isARIPD() const {
  return isMemOp() && MemOp.Op == M68kMemOp::Kind::RegPreDecrement &&
         M68k::AR32RegClass.contains(MemOp.OuterReg);
}
void M68kOperand::addARIPDOperands(MCInst &Inst, unsigned N) const {
  Inst.addOperand(MCOperand::createReg(MemOp.OuterReg));
}

// ARIPI
bool M68kOperand::isARIPI() const {
  return isMemOp() && MemOp.Op == M68kMemOp::Kind::RegPostIncrement &&
         M68k::AR32RegClass.contains(MemOp.OuterReg);
}
void M68kOperand::addARIPIOperands(MCInst &Inst, unsigned N) const {
  Inst.addOperand(MCOperand::createReg(MemOp.OuterReg));
}

// PCD
bool M68kOperand::isPCD() const {
  if (!isMemOp() || MemOp.Op != M68kMemOp::Kind::RegIndirectDisplacement ||
      MemOp.OuterReg != M68k::PC)
    return false;
  MCValue Value;
  const bool GNUWordGOT =
      MemOp.OuterDisp &&
      MemOp.OuterDisp->evaluateAsRelocatable(Value, nullptr) &&
      Value.getSpecifier() == M68k::S_GNU_GOT_W;
  return (!MemOp.AtLeast68020 || GNUWordGOT) &&
         (MemOp.DispSize == 0 || MemOp.DispSize == 16);
}
void M68kOperand::addPCDOperands(MCInst &Inst, unsigned N) const {
  M68kOperand::addExpr(Inst, MemOp.OuterDisp);
}

bool M68kOperand::isDivPairPCD() const {
  if (!isMemOp() ||
      MemOp.Op != M68kMemOp::Kind::RegIndirectDisplacement ||
      MemOp.OuterReg != M68k::PC)
    return false;
  if (MemOp.DispSize != 0 && MemOp.DispSize != 16)
    return false;

  int64_t Value;
  return MemOp.OuterDisp->evaluateAsAbsolute(Value)
             ? isInt<16>(Value)
             : MemOp.DispSize == 16;
}

// PCI
bool M68kOperand::isPCI() const {
  if (!isMemOp() ||
      MemOp.Op != M68kMemOp::Kind::RegIndirectDisplacementIndex ||
      MemOp.OuterReg != M68k::PC ||
      !getM68kMCRegisterClass(M68k::XR32RegClassID).contains(MemOp.InnerReg) ||
      (MemOp.DispSize != 0 && MemOp.DispSize != 8) ||
      (MemOp.Scale != 1 && !MemOp.AtLeast68020))
    return false;

  // Preserve the existing M68000 PC-index behavior, including unresolved
  // brief fixups. On M68020+, select the brief form for explicit :b or a
  // scaled displacement known to fit. Unresolved default-width operands use
  // the full-format PC-index path.
  if (!MemOp.AtLeast68020)
    return MemOp.Scale == 1;
  if (MemOp.DispSize == 8)
    return true;
  if (MemOp.Scale == 1) {
    int64_t Value;
    return MemOp.SunSyntax &&
           MemOp.OuterDisp->evaluateAsAbsolute(Value) && isInt<8>(Value);
  }

  int64_t Value;
  return MemOp.SunSyntax && MemOp.OuterDisp->evaluateAsAbsolute(Value) &&
         isInt<8>(Value);
}
bool M68kOperand::isJMPPCIBrief() const {
  if (!isMemOp() || MemOp.Op != M68kMemOp::Kind::RegIndirectDisplacementIndex ||
      MemOp.OuterReg != M68k::PC ||
      (MemOp.Scale != 1 && !MemOp.AtLeast68020) ||
      (MemOp.DispSize != 0 && MemOp.DispSize != 8) ||
      !getM68kMCRegisterClass(M68k::XR32RegClassID).contains(MemOp.InnerReg))
    return false;

  if (MemOp.DispSize == 8)
    return true;

  // Preserve canonical M68020 scaled JMPs in the full-format path unless
  // the source explicitly requests a brief displacement.
  if (MemOp.Scale != 1 && !MemOp.SunSyntax)
    return false;

  // An unresolved default-width Sun displacement uses a full extension;
  // keep the existing canonical brief-fixup behavior.
  int64_t Res;
  if (MemOp.OuterDisp->evaluateAsAbsolute(Res))
    return isInt<8>(Res);
  return !MemOp.SunSyntax && MemOp.Scale == 1;
}
bool M68kOperand::isJMPPCIBriefW() const {
  if (!isMemOp() || MemOp.Op != M68kMemOp::Kind::RegIndirectDisplacementIndex ||
      MemOp.OuterReg != M68k::PC || MemOp.Scale != 1 ||
      (MemOp.DispSize != 0 && MemOp.DispSize != 8) ||
      !getM68kMCRegisterClass(M68k::XR16RegClassID).contains(MemOp.InnerReg))
    return false;

  // Word-indexed brief JMPs are valid on all CPUs. Use this form only when
  // the displacement is known to fit; unresolved expressions need the full
  // PC-relative fixup selected by the existing 68020+ operand.
  int64_t Res;
  return MemOp.OuterDisp->evaluateAsAbsolute(Res) && isInt<8>(Res);
}
void M68kOperand::addPCIOperands(MCInst &Inst, unsigned N) const {
  M68kOperand::addExpr(Inst, MemOp.OuterDisp);
  Inst.addOperand(MCOperand::createReg(MemOp.InnerReg));
}
void M68kOperand::addPCIScaledOperands(MCInst &Inst, unsigned N) const {
  M68kOperand::addExpr(Inst, MemOp.OuterDisp);
  Inst.addOperand(MCOperand::createReg(MemOp.InnerReg));
  Inst.addOperand(MCOperand::createImm(MemOp.IndexLong));
  Inst.addOperand(MCOperand::createImm(MemOp.Scale));
}

// PCIBD
// We use this to capture all PCI and PCD addressing modes on M68020+.
// In order to leverage the large displacement size.
bool M68kOperand::isPCIBD() const {
  return isMemOp() && MemOp.AtLeast68020 &&
         (MemOp.Op == M68kMemOp::Kind::RegIndirectDisplacementIndex ||
          MemOp.Op == M68kMemOp::Kind::RegIndirectDisplacement) &&
         MemOp.OuterReg == M68k::PC &&
         !(MemOp.SunSyntax &&
           MemOp.Op == M68kMemOp::Kind::RegIndirectDisplacementIndex &&
           MemOp.DispSize != 0) &&
         (MemOp.DispSize == 0 || MemOp.DispSize == 32);
}
bool M68kOperand::isPCIBD32() const {
  return isPCIBD() &&
         // If InnerReg is NoReg, this is essentially a PCD with larger
         // displacement.
         (!MemOp.InnerReg.isValid() ||
          getM68kMCRegisterClass(M68k::XR32RegClassID)
              .contains(MemOp.InnerReg));
}
bool M68kOperand::isGNUGOTPC() const {
  if (!isPCIBD() || MemOp.InnerReg.isValid() || !MemOp.OuterDisp)
    return false;
  MCValue Value;
  return MemOp.OuterDisp->evaluateAsRelocatable(Value, nullptr) &&
         (Value.getSpecifier() == M68k::S_GNU_GOT ||
          Value.getSpecifier() == M68k::S_GNU_GOT_L);
}
bool M68kOperand::isPCIBD16() const {
  return isPCIBD() &&
         getM68kMCRegisterClass(M68k::XR16RegClassID).contains(MemOp.InnerReg);
}
static bool isSunPCIBDWidth(const M68kMemOp &MemOp, bool IndexLong,
                            unsigned BaseDispSize) {
  if (!MemOp.AtLeast68020 || !MemOp.SunSyntax ||
      MemOp.Op != M68kMemOp::Kind::RegIndirectDisplacementIndex ||
      MemOp.OuterReg != M68k::PC || MemOp.DispSize != BaseDispSize ||
      MemOp.IndexLong != IndexLong || !MemOp.InnerReg.isValid())
    return false;

  bool IndexClass =
      IndexLong
          ? getM68kMCRegisterClass(M68k::XR32RegClassID)
                .contains(MemOp.InnerReg)
          : getM68kMCRegisterClass(M68k::XR16RegClassID)
                .contains(MemOp.InnerReg);
  if (!IndexClass)
    return false;

  // Explicit widths describe a physical full-format displacement field.
  // Accept signed displacements and unsigned bit patterns that fit that field;
  // reject values that would silently wrap past its encoded width.
  int64_t Value;
  if (!MemOp.OuterDisp->evaluateAsAbsolute(Value))
    return true;
  if (BaseDispSize == 16)
    return isInt<16>(Value) || isUInt<16>(Value);
  return isInt<32>(Value) || isUInt<32>(Value);
}
bool M68kOperand::isPCIBD32W() const {
  return isMemOp() && isSunPCIBDWidth(MemOp, /*IndexLong=*/true, 16);
}
bool M68kOperand::isPCIBD16W() const {
  return isMemOp() && isSunPCIBDWidth(MemOp, /*IndexLong=*/false, 16);
}
bool M68kOperand::isPCIBD32L() const {
  return isMemOp() && isSunPCIBDWidth(MemOp, /*IndexLong=*/true, 32);
}
bool M68kOperand::isPCIBD16L() const {
  return isMemOp() && isSunPCIBDWidth(MemOp, /*IndexLong=*/false, 32);
}
static bool isDivPairPCIndex(const M68kMemOp &MemOp) {
  if (MemOp.Op != M68kMemOp::Kind::RegIndirectDisplacementIndex ||
      MemOp.OuterReg != M68k::PC || MemOp.Scale != 1 ||
      (MemOp.DispSize != 0 && MemOp.DispSize != 8))
    return false;

  int64_t Value;
  return MemOp.OuterDisp->evaluateAsAbsolute(Value)
             ? isInt<8>(Value)
             : MemOp.DispSize == 8;
}
bool M68kOperand::isDivPairPCIndexW() const {
  return isMemOp() && isDivPairPCIndex(MemOp) && !MemOp.IndexLong &&
         getM68kMCRegisterClass(M68k::XR16RegClassID).contains(MemOp.InnerReg);
}
bool M68kOperand::isDivPairPCIndexL() const {
  return isMemOp() && isDivPairPCIndex(MemOp) && MemOp.IndexLong &&
         getM68kMCRegisterClass(M68k::XR32RegClassID).contains(MemOp.InnerReg);
}
static bool needsFullJMPPCIndexEncoding(const M68kMemOp &MemOp) {
  if (MemOp.Scale != 1)
    return true;

  int64_t Res;
  if (!MemOp.OuterDisp || !MemOp.OuterDisp->evaluateAsAbsolute(Res))
    return MemOp.SunSyntax && MemOp.DispSize == 0;
  return !isInt<8>(Res);
}
bool M68kOperand::isJMPPCIFull32() const {
  if (!isPCIBD32())
    return false;

  // Preserve the existing full PC-displacement form when there is no index.
  if (!MemOp.InnerReg.isValid())
    return true;

  return getM68kMCRegisterClass(M68k::XR32RegClassID)
             .contains(MemOp.InnerReg) &&
         needsFullJMPPCIndexEncoding(MemOp);
}
bool M68kOperand::isJMPPCIFull16() const {
  return isPCIBD16() && !isJMPPCIBriefW();
}
void M68kOperand::addPCIBDOperands(MCInst &Inst, unsigned N) const {
  M68kOperand::addExpr(Inst, MemOp.OuterDisp);
  Inst.addOperand(MCOperand::createReg(MemOp.InnerReg));
  Inst.addOperand(MCOperand::createImm(MemOp.Scale));
}

static inline bool checkRegisterClass(unsigned RegNo, bool Data, bool Address,
                                      bool SP, bool FPDR = false,
                                      bool FPCR = false) {
  switch (RegNo) {
  case M68k::A0:
  case M68k::A1:
  case M68k::A2:
  case M68k::A3:
  case M68k::A4:
  case M68k::A5:
  case M68k::A6:
    return Address;

  case M68k::SP:
    return SP;

  case M68k::D0:
  case M68k::D1:
  case M68k::D2:
  case M68k::D3:
  case M68k::D4:
  case M68k::D5:
  case M68k::D6:
  case M68k::D7:
    return Data;

  case M68k::SR:
  case M68k::CCR:
  case M68k::SFC:
  case M68k::DFC:
  case M68k::CACR:
  case M68k::VBR:
  case M68k::MSP:
  case M68k::USP:
    return false;

  case M68k::FP0:
  case M68k::FP1:
  case M68k::FP2:
  case M68k::FP3:
  case M68k::FP4:
  case M68k::FP5:
  case M68k::FP6:
  case M68k::FP7:
    return FPDR;

  case M68k::FPC:
  case M68k::FPS:
  case M68k::FPIAR:
    return FPCR;

  default:
    llvm_unreachable("unexpected register type");
    return false;
  }
}

bool M68kOperand::isGeneralReg() const {
  if (!isReg())
    return false;

  MCRegister Reg = getReg();
  const MCRegisterClass &XR32 = getM68kMCRegisterClass(M68k::XR32RegClassID);
  if (XR32.contains(Reg))
    return checkRegisterClass(Reg, /*Data=*/true, /*Address=*/true,
                              /*SP=*/true);

  return getM68kMCRegisterClass(M68k::XR16RegClassID).contains(Reg);
}

bool M68kOperand::isSRReg() const {
  return isReg() && getReg() == M68k::SR;
}

bool M68kOperand::isCCRReg() const {
  return isReg() && getReg() == M68k::CCR;
}

bool M68kOperand::isAReg() const {
  return isReg() && checkRegisterClass(getReg(),
                                       /*Data=*/false,
                                       /*Address=*/true, /*SP=*/true);
}

bool M68kOperand::isDReg() const {
  return isReg() && checkRegisterClass(getReg(),
                                       /*Data=*/true,
                                       /*Address=*/false, /*SP=*/false);
}

bool M68kOperand::isFPDReg() const {
  return isReg() && checkRegisterClass(getReg(),
                                       /*Data=*/false,
                                       /*Address=*/false, /*SP=*/false,
                                       /*FPDR=*/true);
}

bool M68kOperand::isFPCReg() const {
  return isReg() && checkRegisterClass(getReg(),
                                       /*Data=*/false,
                                       /*Address=*/false, /*SP=*/false,
                                       /*FPDR=*/false, /*FPCR=*/true);
}

bool M68kOperand::isMOVECControlReg() const {
  if (!isReg())
    return false;
  switch (getReg()) {
  case M68k::SFC:
  case M68k::DFC:
  case M68k::CACR:
  case M68k::VBR:
  case M68k::MSP:
  case M68k::USP:
    return true;
  default:
    return false;
  }
}

bool M68kOperand::isUSPReg() const {
  return Kind == KindTy::MemOp && MemOp.Op == M68kMemOp::Kind::Reg &&
         MemOp.OuterReg == M68k::USP;
}

unsigned M68kAsmParser::validateTargetOperandClass(MCParsedAsmOperand &Op,
                                                   unsigned Kind) {
  M68kOperand &Operand = (M68kOperand &)Op;

  switch (Kind) {
  case MCK_XR16:
  case MCK_SPILL:
    if (Operand.isReg() &&
        checkRegisterClass(Operand.getReg(), true, true, true)) {
      return Match_Success;
    }
    break;

  case MCK_AR16:
  case MCK_AR32:
    if (Operand.isReg() &&
        checkRegisterClass(Operand.getReg(), false, true, true)) {
      return Match_Success;
    }
    break;

  case MCK_AR32_NOSP:
    if (Operand.isReg() &&
        checkRegisterClass(Operand.getReg(), false, true, false)) {
      return Match_Success;
    }
    break;

  case MCK_DR8:
  case MCK_DR16:
  case MCK_DR32:
    if (Operand.isReg() &&
        checkRegisterClass(Operand.getReg(), true, false, false)) {
      return Match_Success;
    }
    break;

  case MCK_AR16_TC:
    if (Operand.isReg() &&
        ((Operand.getReg() == M68k::A0) || (Operand.getReg() == M68k::A1))) {
      return Match_Success;
    }
    break;

  case MCK_DR16_TC:
    if (Operand.isReg() &&
        ((Operand.getReg() == M68k::D0) || (Operand.getReg() == M68k::D1))) {
      return Match_Success;
    }
    break;

  case MCK_XR16_TC:
    if (Operand.isReg() &&
        ((Operand.getReg() == M68k::D0) || (Operand.getReg() == M68k::D1) ||
         (Operand.getReg() == M68k::A0) || (Operand.getReg() == M68k::A1))) {
      return Match_Success;
    }
    break;
  }

  return Match_InvalidOperand;
}

bool M68kAsmParser::parseRegisterName(MCRegister &RegNo, SMLoc Loc,
                                      StringRef RegisterName) {
  auto RegisterNameLower = RegisterName.lower();

  if (RegisterNameLower == "vbr") {
    RegNo = M68k::VBR;
    return true;
  } else if (RegisterNameLower == "sfc") {
    RegNo = M68k::SFC;
    return true;
  } else if (RegisterNameLower == "dfc") {
    RegNo = M68k::DFC;
    return true;
  } else if (RegisterNameLower == "cacr") {
    RegNo = M68k::CACR;
    return true;
  } else if (RegisterNameLower == "msp") {
    RegNo = M68k::MSP;
    return true;
  } else if (RegisterNameLower == "usp") {
    RegNo = M68k::USP;
    return true;
  }

  // CCR and SR register.  GAS accepted both CC and CCR for the CCR register.
  if (RegisterNameLower == "cc" || RegisterNameLower == "ccr") {
    RegNo = M68k::CCR;
    return true;
  } else if (RegisterNameLower == "sr") {
    RegNo = M68k::SR;
    return true;
  }

  // Parse simple general-purpose registers.
  if (RegisterNameLower.size() == 2) {

    switch (RegisterNameLower[0]) {
    case 'f':
      if (RegisterNameLower[1] == 'p') {
        RegNo = M68k::A6;
        return true;
      }
      break;
    case 'd':
    case 'a': {
      if (isdigit(RegisterNameLower[1])) {
        unsigned IndexOffset = (RegisterNameLower[0] == 'a') ? 8 : 0;
        unsigned RegIndex = (unsigned)(RegisterNameLower[1] - '0');
        if (RegIndex < 8) {
          RegNo = getRegisterByIndex(IndexOffset + RegIndex);
          return true;
        }
      }
      break;
    }

    case 's':
      if (RegisterNameLower[1] == 'p') {
        RegNo = M68k::SP;
        return true;
      } else if (RegisterNameLower[1] == 'r') {
        RegNo = M68k::SR;
        return true;
      }
      break;

    case 'p':
      if (RegisterNameLower[1] == 'c') {
        RegNo = M68k::PC;
        return true;
      }
      break;
    }
  } else if (StringRef(RegisterNameLower).starts_with("fp") &&
             RegisterNameLower.size() > 2) {
    auto RegIndex = unsigned(RegisterNameLower[2] - '0');
    if (RegIndex < 8 && RegisterNameLower.size() == 3) {
      // Floating point data register.
      RegNo = getRegisterByIndex(16 + RegIndex);
      return true;
    } else {
      // Floating point control register.
      RegNo = StringSwitch<unsigned>(RegisterNameLower)
                  .Cases({"fpc", "fpcr"}, M68k::FPC)
                  .Cases({"fps", "fpsr"}, M68k::FPS)
                  .Cases({"fpi", "fpiar"}, M68k::FPIAR)
                  .Default(M68k::NoRegister);
      return RegNo != M68k::NoRegister;
    }
  }

  return false;
}

ParseStatus M68kAsmParser::parseRegister(MCRegister &RegNo,
                                         bool WithSizeSuffix) {
  bool HasPercent = false;
  AsmToken PercentToken;

  LLVM_DEBUG(dbgs() << "parseRegister "; getTok().dump(dbgs()); dbgs() << "\n");

  if (getTok().is(AsmToken::Percent)) {
    HasPercent = true;
    PercentToken = Lex();
  } else if (!RegisterPrefixOptional.getValue() && !ParseSunSyntax &&
             !(ParseLegacyFPUControl &&
               Parser.getTok().is(AsmToken::Identifier) &&
               (Parser.getTok().getString().equals_insensitive("fpc") ||
                Parser.getTok().getString().equals_insensitive("fps")))) {
    return ParseStatus::NoMatch;
  }

  if (!Parser.getTok().is(AsmToken::Identifier)) {
    if (HasPercent) {
      getLexer().UnLex(PercentToken);
    }
    return ParseStatus::NoMatch;
  }

  auto RegisterName = Parser.getTok().getString();
  unsigned RegSize = 4;
  if (WithSizeSuffix && (RegisterName.ends_with_insensitive(".w") ||
                         RegisterName.ends_with_insensitive(".l"))) {
    if (RegisterName.ends_with_insensitive(".w"))
      RegSize = 2;
    RegisterName = RegisterName.drop_back(2);
  }

  if (!parseRegisterName(RegNo, Parser.getLexer().getLoc(), RegisterName)) {
    if (HasPercent) {
      getLexer().UnLex(PercentToken);
    }
    return ParseStatus::NoMatch;
  }
  if (RegSize == 2)
    RegNo = MRI->getSubReg(RegNo, M68k::MxSubRegIndex16Lo);

  Parser.Lex();
  return ParseStatus::Success;
}

bool M68kAsmParser::parseRegister(MCRegister &Reg, SMLoc &StartLoc,
                                  SMLoc &EndLoc) {
  ParseStatus Result = tryParseRegister(Reg, StartLoc, EndLoc);
  if (!Result.isSuccess())
    return Error(StartLoc, "expected register");

  return false;
}

ParseStatus M68kAsmParser::tryParseRegister(MCRegister &Reg, SMLoc &StartLoc,
                                            SMLoc &EndLoc) {
  StartLoc = getLexer().getLoc();
  ParseStatus Result = parseRegister(Reg);
  EndLoc = getLexer().getLoc();
  return Result;
}

bool M68kAsmParser::isExpr() {
  switch (Parser.getTok().getKind()) {
  case AsmToken::Identifier:
  case AsmToken::Integer:
    return true;
  case AsmToken::Minus:
    return getLexer().peekTok().getKind() == AsmToken::Integer;

  default:
    return false;
  }
}

ParseStatus M68kAsmParser::parseImm(OperandVector &Operands) {
  if (getLexer().isNot(AsmToken::Hash))
    return ParseStatus::NoMatch;
  SMLoc Start = getLexer().getLoc();
  Parser.Lex();

  SMLoc End;
  const MCExpr *Expr;

  if (getParser().parseExpression(Expr, End))
    return ParseStatus::Failure;

  // The original Sun assembler accepts a long-size annotation on immediate
  // expressions (for example, #_mem_timing:l). The instruction's operand
  // format still selects the encoded immediate width and relocation kind.
  // Other suffixes need additional historical range-checking semantics, so
  // reject them rather than silently treating them as if they were :l.
  if (getLexer().is(AsmToken::Colon)) {
    SMLoc WidthLoc = getLexer().getLoc();
    Parser.Lex();
    if (getLexer().isNot(AsmToken::Identifier))
      return Error(getLexer().getLoc(), "expected l after :");

    if (Parser.getTok().getString() != "l")
      return Error(WidthLoc,
                   "only :l is supported after an immediate expression");
    Parser.Lex();
  }

  Operands.push_back(M68kOperand::createImm(Expr, Start, End));
  return ParseStatus::Success;
}

ParseStatus M68kAsmParser::parseBitfieldMemOp(OperandVector &Operands) {
  // Recognize the canonical (%An){%Dn:%Dn} form and Sun's An@{Dn:Dn}
  // spelling. Leave other memory operands unconsumed for their normal parser.
  const bool IsSunSyntax = getLexer().isNot(AsmToken::LParen);
  AsmToken Lookahead[5];
  unsigned NumLookahead = getLexer().peekTokens(Lookahead);
  unsigned SelectorBraceIndex = 0;
  if (IsSunSyntax) {
    const bool HasPercent = getLexer().is(AsmToken::Percent);
    if ((HasPercent &&
         (NumLookahead == 0 || Lookahead[0].isNot(AsmToken::Identifier))) ||
        (!HasPercent && getLexer().isNot(AsmToken::Identifier)))
      return ParseStatus::NoMatch;

    StringRef BaseName = HasPercent ? Lookahead[0].getString()
                                    : getLexer().getTok().getString();
    const unsigned AfterBaseIndex = HasPercent ? 1 : 0;
    const bool HasEmbeddedAt = BaseName.ends_with("@");
    if (HasEmbeddedAt)
      BaseName = BaseName.drop_back();
    if (BaseName.empty())
      return ParseStatus::NoMatch;
    if (!HasPercent && !RegisterPrefixOptional.getValue() && !ParseSunSyntax)
      return ParseStatus::NoMatch;

    if (HasEmbeddedAt) {
      if (NumLookahead <= AfterBaseIndex ||
          Lookahead[AfterBaseIndex].isNot(AsmToken::LCurly))
        return ParseStatus::NoMatch;
      SelectorBraceIndex = AfterBaseIndex;
    } else if (NumLookahead <= AfterBaseIndex + 1 ||
               Lookahead[AfterBaseIndex].isNot(AsmToken::At) ||
               Lookahead[AfterBaseIndex + 1].isNot(AsmToken::LCurly)) {
      return ParseStatus::NoMatch;
    } else {
      SelectorBraceIndex = AfterBaseIndex + 1;
    }
  } else if (NumLookahead < 4 ||
             Lookahead[0].isNot(AsmToken::Percent) ||
             Lookahead[1].isNot(AsmToken::Identifier) ||
             Lookahead[2].isNot(AsmToken::RParen) ||
             Lookahead[3].isNot(AsmToken::LCurly)) {
    return ParseStatus::NoMatch;
  } else {
    SelectorBraceIndex = 3;
  }

  // Static selectors have their own matcher. Leave those forms available for
  // that parser instead of consuming the memory wrapper and reporting a
  // misleading register-selector error here.
  if (NumLookahead > SelectorBraceIndex + 1 &&
      (Lookahead[SelectorBraceIndex + 1].is(AsmToken::Hash) ||
       Lookahead[SelectorBraceIndex + 1].is(AsmToken::Minus) ||
       Lookahead[SelectorBraceIndex + 1].is(AsmToken::Integer)))
    return ParseStatus::NoMatch;

  SMLoc Start = getLexer().getLoc();
  MCRegister BaseReg;
  const MCRegisterClass &AR32 = getM68kMCRegisterClass(M68k::AR32RegClassID);
  ParseStatus Result = ParseStatus::NoMatch;
  if (IsSunSyntax) {
    if (getLexer().is(AsmToken::Percent))
      Parser.Lex();

    if (getLexer().isNot(AsmToken::Identifier))
      return Error(getLexer().getLoc(),
                   "expected address register in bit-field operand");
    StringRef RegisterName = getLexer().getTok().getString();
    const bool HasEmbeddedAt = RegisterName.ends_with("@");
    if (HasEmbeddedAt)
      RegisterName = RegisterName.drop_back();
    if (!parseRegisterName(BaseReg, getLexer().getLoc(), RegisterName))
      return Error(getLexer().getLoc(),
                   "expected address register in bit-field operand");
    Parser.Lex();
    if (!HasEmbeddedAt) {
      if (getLexer().isNot(AsmToken::At))
        return Error(getLexer().getLoc(), "expected @ after bit-field base");
      Parser.Lex();
    }
  } else {
    Parser.Lex(); // (
    Result = parseRegister(BaseReg);
    if (!Result.isSuccess())
      return Error(getLexer().getLoc(),
                   "expected address register in bit-field operand");
    if (getLexer().isNot(AsmToken::RParen))
      return Error(getLexer().getLoc(),
                   "expected ) after bit-field memory base");
    Parser.Lex();
  }
  if (!AR32.contains(BaseReg))
    return Error(Start, "bit-field memory base must be an address register");

  if (getLexer().isNot(AsmToken::LCurly))
    return Error(getLexer().getLoc(), "expected { before bit-field selectors");
  Parser.Lex();

  const MCRegisterClass &DR32 = getM68kMCRegisterClass(M68k::DR32RegClassID);
  MCRegister OffsetReg;
  Result = parseRegister(OffsetReg);
  if (!Result.isSuccess())
    return Error(getLexer().getLoc(),
                 "expected data register for bit-field offset");
  if (!DR32.contains(OffsetReg))
    return Error(Start, "bit-field offset register must be a data register");
  if (getLexer().isNot(AsmToken::Colon))
    return Error(getLexer().getLoc(), "expected : between bit-field selectors");
  Parser.Lex();

  MCRegister WidthReg;
  Result = parseRegister(WidthReg);
  if (!Result.isSuccess())
    return Error(getLexer().getLoc(),
                 "expected data register for bit-field width");
  if (!DR32.contains(WidthReg))
    return Error(Start, "bit-field width register must be a data register");
  if (getLexer().isNot(AsmToken::RCurly))
    return Error(getLexer().getLoc(), "expected } after bit-field selectors");
  Parser.Lex();

  M68kBitfieldMemOp BitfieldMemOp{BaseReg, OffsetReg, WidthReg};
  Operands.push_back(M68kOperand::createBitfieldMemOp(BitfieldMemOp, Start,
                                                      getLexer().getLoc()));
  return ParseStatus::Success;
}

ParseStatus M68kAsmParser::parseBitfieldMixedMemOp(OperandVector &Operands) {
  // Recognize only an address-register indirect operand followed by mixed
  // dynamic-offset/static-width selectors. Leave other operands untouched.
  const bool IsSunSyntax = getLexer().isNot(AsmToken::LParen);
  AsmToken Lookahead[5];
  unsigned NumLookahead = getLexer().peekTokens(Lookahead);
  unsigned SelectorBraceIndex = 0;
  if (IsSunSyntax) {
    const bool HasPercent = getLexer().is(AsmToken::Percent);
    if ((HasPercent &&
         (NumLookahead == 0 || Lookahead[0].isNot(AsmToken::Identifier))) ||
        (!HasPercent && getLexer().isNot(AsmToken::Identifier)))
      return ParseStatus::NoMatch;

    StringRef BaseName = HasPercent ? Lookahead[0].getString()
                                    : getLexer().getTok().getString();
    const unsigned AfterBaseIndex = HasPercent ? 1 : 0;
    const bool HasEmbeddedAt = BaseName.ends_with("@");
    if (HasEmbeddedAt)
      BaseName = BaseName.drop_back();
    if (BaseName.empty() ||
        (!HasPercent && !RegisterPrefixOptional.getValue() && !ParseSunSyntax))
      return ParseStatus::NoMatch;

    if (HasEmbeddedAt) {
      if (NumLookahead <= AfterBaseIndex ||
          Lookahead[AfterBaseIndex].isNot(AsmToken::LCurly))
        return ParseStatus::NoMatch;
      SelectorBraceIndex = AfterBaseIndex;
    } else if (NumLookahead <= AfterBaseIndex + 1 ||
               Lookahead[AfterBaseIndex].isNot(AsmToken::At) ||
               Lookahead[AfterBaseIndex + 1].isNot(AsmToken::LCurly)) {
      return ParseStatus::NoMatch;
    } else {
      SelectorBraceIndex = AfterBaseIndex + 1;
    }
  } else if (NumLookahead < 4 ||
             Lookahead[0].isNot(AsmToken::Percent) ||
             Lookahead[1].isNot(AsmToken::Identifier) ||
             Lookahead[2].isNot(AsmToken::RParen) ||
             Lookahead[3].isNot(AsmToken::LCurly)) {
    return ParseStatus::NoMatch;
  } else {
    SelectorBraceIndex = 3;
  }

  // The static-offset/static-width form is handled by the static matcher.
  if (NumLookahead > SelectorBraceIndex + 1 &&
      (Lookahead[SelectorBraceIndex + 1].is(AsmToken::Hash) ||
       Lookahead[SelectorBraceIndex + 1].is(AsmToken::Minus) ||
       Lookahead[SelectorBraceIndex + 1].is(AsmToken::Integer)))
    return ParseStatus::NoMatch;

  SMLoc Start = getLexer().getLoc();
  MCRegister BaseReg;
  const MCRegisterClass &AR32 = getM68kMCRegisterClass(M68k::AR32RegClassID);
  ParseStatus Result = ParseStatus::NoMatch;
  if (IsSunSyntax) {
    if (getLexer().is(AsmToken::Percent))
      Parser.Lex();
    if (getLexer().isNot(AsmToken::Identifier))
      return Error(getLexer().getLoc(),
                   "expected address register in bit-field operand");
    StringRef RegisterName = getLexer().getTok().getString();
    const bool HasEmbeddedAt = RegisterName.ends_with("@");
    if (HasEmbeddedAt)
      RegisterName = RegisterName.drop_back();
    if (!parseRegisterName(BaseReg, getLexer().getLoc(), RegisterName))
      return Error(getLexer().getLoc(),
                   "expected address register in bit-field operand");
    Parser.Lex();
    if (!HasEmbeddedAt) {
      if (getLexer().isNot(AsmToken::At))
        return Error(getLexer().getLoc(), "expected @ after bit-field base");
      Parser.Lex();
    }
  } else {
    Parser.Lex(); // (
    Result = parseRegister(BaseReg);
    if (!Result.isSuccess())
      return Error(getLexer().getLoc(),
                   "expected address register in bit-field operand");
    if (getLexer().isNot(AsmToken::RParen))
      return Error(getLexer().getLoc(),
                   "expected ) after bit-field memory base");
    Parser.Lex();
  }
  if (!AR32.contains(BaseReg))
    return Error(Start, "bit-field memory base must be an address register");

  if (getLexer().isNot(AsmToken::LCurly))
    return Error(getLexer().getLoc(), "expected { before bit-field selectors");
  Parser.Lex();

  const MCRegisterClass &DR32 = getM68kMCRegisterClass(M68k::DR32RegClassID);
  MCRegister OffsetReg;
  Result = parseRegister(OffsetReg);
  if (!Result.isSuccess())
    return Error(getLexer().getLoc(),
                 "expected data register for bit-field offset");
  if (!DR32.contains(OffsetReg))
    return Error(Start, "bit-field offset register must be a data register");
  if (getLexer().isNot(AsmToken::Colon))
    return Error(getLexer().getLoc(), "expected : between bit-field selectors");
  Parser.Lex();

  parseOptionalToken(AsmToken::Hash);
  bool Negative = parseOptionalToken(AsmToken::Minus);
  if (getLexer().isNot(AsmToken::Integer))
    return Error(getLexer().getLoc(), "expected integer bit-field width");
  int64_t Width = Parser.getTok().getIntVal();
  Parser.Lex();
  if (Width < 0 || Width > 32)
    Width = Negative ? -1 : 33;
  else if (Negative)
    Width = -Width;
  if (Width < 1 || Width > 32)
    return Error(Start, "static bit-field width must be in the range 1..32");
  if (getLexer().isNot(AsmToken::RCurly))
    return Error(getLexer().getLoc(), "expected } after bit-field selectors");
  Parser.Lex();

  M68kBitfieldMixedMemOp BitfieldMixedMemOp{
      BaseReg, OffsetReg, static_cast<uint8_t>(Width == 32 ? 0 : Width)};
  Operands.push_back(M68kOperand::createBitfieldMixedMemOp(
      BitfieldMixedMemOp, Start, getLexer().getLoc()));
  return ParseStatus::Success;
}

ParseStatus M68kAsmParser::parseBitfieldMixedRegOp(OperandVector &Operands) {
  // Recognize Dn{Dn:static-width}. Check the selector shape before consuming
  // the base register so static selectors can use their existing matcher.
  const bool HasPercent = getLexer().is(AsmToken::Percent);
  AsmToken Lookahead[4];
  unsigned NumLookahead = getLexer().peekTokens(Lookahead);
  unsigned BraceIndex = 1;
  if (HasPercent) {
    if (NumLookahead < 3 || Lookahead[0].isNot(AsmToken::Identifier) ||
        Lookahead[1].isNot(AsmToken::LCurly))
      return ParseStatus::NoMatch;
    BraceIndex = 1;
  } else {
    if ((!RegisterPrefixOptional.getValue() && !ParseSunSyntax) ||
        getLexer().isNot(AsmToken::Identifier) || NumLookahead < 2 ||
        Lookahead[0].isNot(AsmToken::LCurly))
      return ParseStatus::NoMatch;
    BraceIndex = 0;
  }
  if (NumLookahead <= BraceIndex + 1 ||
      (Lookahead[BraceIndex + 1].isNot(AsmToken::Percent) &&
       Lookahead[BraceIndex + 1].isNot(AsmToken::Identifier)))
    return ParseStatus::NoMatch;

  SMLoc Start = getLexer().getLoc();
  MCRegister Reg;
  ParseStatus Result = parseRegister(Reg);
  if (!Result.isSuccess())
    return Result;
  const MCRegisterClass &DR32 = getM68kMCRegisterClass(M68k::DR32RegClassID);
  if (!DR32.contains(Reg))
    return Error(Start, "dynamic bit-field base must be a data register");
  if (getLexer().isNot(AsmToken::LCurly))
    return Error(getLexer().getLoc(), "expected { before bit-field selectors");
  Parser.Lex();

  MCRegister OffsetReg;
  Result = parseRegister(OffsetReg);
  if (!Result.isSuccess())
    return Error(getLexer().getLoc(),
                 "expected data register for bit-field offset");
  if (!DR32.contains(OffsetReg))
    return Error(Start, "bit-field offset register must be a data register");
  if (getLexer().isNot(AsmToken::Colon))
    return Error(getLexer().getLoc(), "expected : between bit-field selectors");
  Parser.Lex();

  parseOptionalToken(AsmToken::Hash);
  bool Negative = parseOptionalToken(AsmToken::Minus);
  if (getLexer().isNot(AsmToken::Integer))
    return Error(getLexer().getLoc(), "expected integer bit-field width");
  int64_t Width = Parser.getTok().getIntVal();
  Parser.Lex();
  if (Width < 0 || Width > 32)
    Width = Negative ? -1 : 33;
  else if (Negative)
    Width = -Width;
  if (Width < 1 || Width > 32)
    return Error(Start, "static bit-field width must be in the range 1..32");
  if (getLexer().isNot(AsmToken::RCurly))
    return Error(getLexer().getLoc(), "expected } after bit-field selectors");
  Parser.Lex();

  M68kBitfieldMixedRegOp BitfieldMixedRegOp{
      Reg, OffsetReg, static_cast<uint8_t>(Width == 32 ? 0 : Width)};
  Operands.push_back(M68kOperand::createBitfieldMixedRegOp(
      BitfieldMixedRegOp, Start, getLexer().getLoc()));
  return ParseStatus::Success;
}

ParseStatus M68kAsmParser::parseBitfieldAbsMemOp(OperandVector &Operands) {
  // Absolute bit-field syntax is an ordinary address expression followed by
  // selectors. Preflight for that brace before parsing so ordinary symbols
  // and expressions remain available to other operand matchers.
  if (getLexer().is(AsmToken::Percent) || getLexer().is(AsmToken::LParen) ||
      getLexer().is(AsmToken::EndOfStatement) ||
      getLexer().is(AsmToken::Eof))
    return ParseStatus::NoMatch;

  if (getLexer().is(AsmToken::Identifier)) {
    MCRegister Reg;
    StringRef Name = getLexer().getTok().getString();
    // Sun syntax may lex An@ as one identifier. Keep it out of the absolute
    // address matcher so the d16(An) bit-field operand can handle An@(d16).
    if (Name.ends_with("@"))
      Name = Name.drop_back();
    if (parseRegisterName(Reg, getLexer().getLoc(), Name))
      return ParseStatus::NoMatch;
  }

  SmallVector<AsmToken, 16> Lookahead(16);
  SmallVector<AsmToken, 17> Tokens;
  size_t NumLookahead = 0;
  while (true) {
    NumLookahead = getLexer().peekTokens(Lookahead);
    bool AtEnd = false;
    for (size_t I = 0; I != NumLookahead; ++I) {
      if (Lookahead[I].is(AsmToken::EndOfStatement) ||
          Lookahead[I].is(AsmToken::Eof)) {
        NumLookahead = I;
        AtEnd = true;
        break;
      }
    }
    if (AtEnd || NumLookahead < Lookahead.size())
      break;
    Lookahead.resize(Lookahead.size() * 2);
  }
  Tokens.push_back(getLexer().getTok());
  for (size_t I = 0; I != NumLookahead; ++I)
    Tokens.push_back(Lookahead[I]);

  unsigned Nesting = 0;
  bool HasSelectorBrace = false;
  size_t SelectorBraceIndex = Tokens.size();
  for (size_t I = 0; I != Tokens.size(); ++I) {
    const AsmToken &Token = Tokens[I];
    if (Token.is(AsmToken::Comma) && Nesting == 0)
      break;
    if (Token.is(AsmToken::LCurly) && Nesting == 0) {
      HasSelectorBrace = true;
      SelectorBraceIndex = I;
      break;
    }
    if (Token.is(AsmToken::LParen) || Token.is(AsmToken::LBrac))
      ++Nesting;
    else if (Token.is(AsmToken::RParen) || Token.is(AsmToken::RBrac)) {
      if (Nesting == 0)
        break;
      --Nesting;
    }
  }
  if (!HasSelectorBrace)
    return ParseStatus::NoMatch;

  // A displacement expression followed by (%An){...} is the ordinary
  // d16(An) bit-field form. Let the static-memory matcher handle it instead
  // of consuming the displacement expression as an absolute address.
  if (SelectorBraceIndex >= 4 &&
      Tokens[SelectorBraceIndex - 1].is(AsmToken::RParen) &&
      Tokens[SelectorBraceIndex - 2].is(AsmToken::Identifier) &&
      Tokens[SelectorBraceIndex - 3].is(AsmToken::Percent) &&
      Tokens[SelectorBraceIndex - 4].is(AsmToken::LParen)) {
    MCRegister BaseReg;
    if (parseRegisterName(BaseReg, getLexer().getLoc(),
                          Tokens[SelectorBraceIndex - 2].getString()) &&
        getM68kMCRegisterClass(M68k::AR32RegClassID).contains(BaseReg))
      return ParseStatus::NoMatch;
  }

  SMLoc Start = getLexer().getLoc();
  const MCExpr *Addr;
  SMLoc End;
  if (Parser.parseExpression(Addr, End))
    return ParseStatus::Failure;

  if (getLexer().is(AsmToken::Colon)) {
    SMLoc WidthLoc = getLexer().getLoc();
    Parser.Lex();
    if (getLexer().isNot(AsmToken::Identifier))
      return Error(getLexer().getLoc(), "expected l after :");
    if (Parser.getTok().getString() != "l")
      return Error(WidthLoc,
                   "absolute bit-field addresses require :l");
    Parser.Lex();
  }

  int64_t AddrValue;
  if (Addr->evaluateAsAbsolute(AddrValue) &&
      !isInt<32>(AddrValue) && !isUInt<32>(AddrValue))
    return Error(Start, "absolute bit-field address does not fit in 32 bits");

  if (getLexer().isNot(AsmToken::LCurly))
    return Error(getLexer().getLoc(), "expected { before bit-field selectors");
  Parser.Lex();

  auto ParseStaticSelector = [&](bool IsWidth, uint8_t &Value) -> ParseStatus {
    SMLoc SelectorLoc = getLexer().getLoc();
    parseOptionalToken(AsmToken::Hash);
    bool Negative = parseOptionalToken(AsmToken::Minus);
    if (getLexer().isNot(AsmToken::Integer))
      return Error(SelectorLoc, "expected integer bit-field selector");
    int64_t Magnitude = Parser.getTok().getIntVal();
    Parser.Lex();
    int64_t Selector = Magnitude < 0 || Magnitude > 32
                           ? (Negative ? -33 : 33)
                           : (Negative ? -Magnitude : Magnitude);
    if (IsWidth) {
      if (Selector < 1 || Selector > 32)
        return Error(Start,
                     "static bit-field width must be in the range 1..32");
      Value = static_cast<uint8_t>(Selector == 32 ? 0 : Selector);
    } else {
      if (Selector < 0 || Selector > 31)
        return Error(Start,
                     "static bit-field offset must be in the range 0..31");
      Value = static_cast<uint8_t>(Selector);
    }
    return ParseStatus::Success;
  };

  uint8_t Offset;
  ParseStatus Result = ParseStaticSelector(false, Offset);
  if (!Result.isSuccess())
    return Result;
  if (getLexer().isNot(AsmToken::Colon))
    return Error(getLexer().getLoc(), "expected : between bit-field selectors");
  Parser.Lex();
  uint8_t Width;
  Result = ParseStaticSelector(true, Width);
  if (!Result.isSuccess())
    return Result;
  if (getLexer().isNot(AsmToken::RCurly))
    return Error(getLexer().getLoc(), "expected } after bit-field selectors");
  Parser.Lex();

  M68kBitfieldAbsMemOp BitfieldAbsMemOp{Addr, Offset, Width};
  Operands.push_back(M68kOperand::createBitfieldAbsMemOp(
      BitfieldAbsMemOp, Start, getLexer().getLoc()));
  return ParseStatus::Success;
}

ParseStatus M68kAsmParser::parseBitfieldStaticMemOp(
    OperandVector &Operands) {
  // Recognize only d16(An){static selectors} and
  // An@(displacement expression){static selectors}. Preflight the complete
  // wrapper before consuming so
  // ordinary memory and dynamic bit-field candidates retain their operands.
  SmallVector<AsmToken, 16> Lookahead(16);
  SmallVector<AsmToken, 17> Tokens;
  size_t NumTokens = 0;
  while (true) {
    NumTokens = getLexer().peekTokens(Lookahead);
    bool AtEnd = false;
    for (size_t I = 0; I != NumTokens; ++I) {
      if (Lookahead[I].is(AsmToken::EndOfStatement) ||
          Lookahead[I].is(AsmToken::Eof)) {
        NumTokens = I;
        AtEnd = true;
        break;
      }
    }
    if (AtEnd || NumTokens < Lookahead.size())
      break;
    Lookahead.resize(Lookahead.size() * 2);
  }
  Tokens.push_back(getLexer().getTok());
  for (size_t I = 0; I != NumTokens; ++I)
    Tokens.push_back(Lookahead[I]);

  // A GNU displacement expression is followed by the exact (%An){...}
  // wrapper. Scan the whole operand so long symbol expressions are preserved.
  size_t SelectorBraceIndex = Tokens.size();
  unsigned Nesting = 0;
  for (size_t I = 0; I != Tokens.size(); ++I) {
    const AsmToken &Token = Tokens[I];
    if (Token.is(AsmToken::Comma) && Nesting == 0)
      break;
    if (Token.is(AsmToken::LCurly) && Nesting == 0) {
      SelectorBraceIndex = I;
      break;
    }
    if (Token.is(AsmToken::LParen) || Token.is(AsmToken::LBrac))
      ++Nesting;
    else if (Token.is(AsmToken::RParen) || Token.is(AsmToken::RBrac)) {
      if (Nesting == 0)
        break;
      --Nesting;
    }
  }
  bool IsGNUDisplacedForm = false;
  if (SelectorBraceIndex >= 5 &&
      Tokens[SelectorBraceIndex - 1].is(AsmToken::RParen) &&
      Tokens[SelectorBraceIndex - 2].is(AsmToken::Identifier) &&
      Tokens[SelectorBraceIndex - 3].is(AsmToken::Percent) &&
      Tokens[SelectorBraceIndex - 4].is(AsmToken::LParen)) {
    MCRegister BaseReg;
    IsGNUDisplacedForm =
        parseRegisterName(BaseReg, getLexer().getLoc(),
                          Tokens[SelectorBraceIndex - 2].getString()) &&
        getM68kMCRegisterClass(M68k::AR32RegClassID).contains(BaseReg);
  }

  const bool IsSunForm =
      !IsGNUDisplacedForm &&
      (getLexer().is(AsmToken::Percent) ||
       getLexer().is(AsmToken::Identifier));
  unsigned LParenIndex = 0;
  if (IsSunForm) {
    const bool HasPercent = getLexer().is(AsmToken::Percent);
    if (!HasPercent && !RegisterPrefixOptional.getValue() && !ParseSunSyntax)
      return ParseStatus::NoMatch;
    StringRef BaseName;
    const unsigned AfterBaseIndex = HasPercent ? 1 : 0;
    if (HasPercent) {
      if (NumTokens == 0 || Lookahead[0].isNot(AsmToken::Identifier))
        return ParseStatus::NoMatch;
      BaseName = Lookahead[0].getString();
    } else {
      if (getLexer().isNot(AsmToken::Identifier))
        return ParseStatus::NoMatch;
      BaseName = getLexer().getTok().getString();
    }
    const bool HasEmbeddedAt = BaseName.ends_with("@");
    if (HasEmbeddedAt)
      BaseName = BaseName.drop_back();
    if (BaseName.empty())
      return ParseStatus::NoMatch;

    if (HasEmbeddedAt) {
      if (NumTokens <= AfterBaseIndex ||
          Lookahead[AfterBaseIndex].isNot(AsmToken::LParen))
        return ParseStatus::NoMatch;
      LParenIndex = AfterBaseIndex;
    } else {
      if (NumTokens <= AfterBaseIndex + 1 ||
          Lookahead[AfterBaseIndex].isNot(AsmToken::At) ||
          Lookahead[AfterBaseIndex + 1].isNot(AsmToken::LParen))
        return ParseStatus::NoMatch;
      LParenIndex = AfterBaseIndex + 1;
    }

    // Allow absolute expressions of any length, while making sure the closing
    // parenthesis is immediately followed by the selector brace before
    // expression parsing consumes any tokens. peekTokens is side-effect free;
    // grow the lookahead only when the current buffer ends inside the wrapper.
    auto HasSelectorBraceAfterDisplacement = [&]() {
      while (true) {
        NumTokens = getLexer().peekTokens(Lookahead);
        unsigned Depth = 0;
        for (size_t I = LParenIndex; I < NumTokens; ++I) {
          if (Lookahead[I].is(AsmToken::EndOfStatement) ||
              Lookahead[I].is(AsmToken::Eof))
            return false;
          if (Lookahead[I].is(AsmToken::LParen)) {
            ++Depth;
          } else if (Lookahead[I].is(AsmToken::RParen)) {
            if (Depth == 0)
              return false;
            if (--Depth == 0) {
              if (I + 1 < NumTokens)
                return Lookahead[I + 1].is(AsmToken::LCurly);
              break;
            }
          }
        }
        if (NumTokens < Lookahead.size())
          return false;
        Lookahead.resize(Lookahead.size() * 2);
      }
    };
    if (!HasSelectorBraceAfterDisplacement())
      return ParseStatus::NoMatch;
  } else if (!IsGNUDisplacedForm)
    return ParseStatus::NoMatch;

  SMLoc Start = getLexer().getLoc();
  int64_t Disp = 0;
  const MCExpr *DispExpr = nullptr;
  MCRegister BaseReg;
  ParseStatus Result;
  if (IsSunForm) {
    if (getLexer().is(AsmToken::Percent))
      Parser.Lex();
    if (getLexer().isNot(AsmToken::Identifier))
      return Error(getLexer().getLoc(),
                   "expected address register in bit-field operand");
    StringRef RegisterName = getLexer().getTok().getString();
    const bool HasEmbeddedAt = RegisterName.ends_with("@");
    if (HasEmbeddedAt)
      RegisterName = RegisterName.drop_back();
    if (!parseRegisterName(BaseReg, getLexer().getLoc(), RegisterName))
      return Error(getLexer().getLoc(),
                   "expected address register in bit-field operand");
    Parser.Lex();
    if (!HasEmbeddedAt) {
      if (getLexer().isNot(AsmToken::At))
        return Error(getLexer().getLoc(),
                     "expected @ before bit-field displacement");
      Parser.Lex();
    }
    if (getLexer().isNot(AsmToken::LParen))
      return Error(getLexer().getLoc(), "expected ( after bit-field @");
    Parser.Lex();

    const MCExpr *ParsedDispExpr;
    SMLoc DispEnd;
    if (Parser.parseExpression(ParsedDispExpr, DispEnd))
      return ParseStatus::Failure;
    if (!ParsedDispExpr->evaluateAsAbsolute(Disp))
      return Error(Start, "static bit-field displacement must be an integer");
    if (!isInt<16>(Disp))
      return Error(Start, "static bit-field displacement is out of range");
  } else {
    const MCExpr *ParsedDispExpr;
    SMLoc DispEnd;
    if (Parser.parseExpression(ParsedDispExpr, DispEnd))
      return ParseStatus::Failure;
    if (!ParsedDispExpr->evaluateAsAbsolute(Disp))
      DispExpr = ParsedDispExpr;
    else if (!isInt<16>(Disp))
      return Error(Start, "static bit-field displacement is out of range");

    if (getLexer().isNot(AsmToken::LParen))
      return Error(getLexer().getLoc(),
                   "expected ( after bit-field displacement");
    Parser.Lex();

    Result = parseRegister(BaseReg);
    if (!Result.isSuccess())
      return Error(getLexer().getLoc(),
                   "expected address register in bit-field operand");
  }
  const MCRegisterClass &AR32 = getM68kMCRegisterClass(M68k::AR32RegClassID);
  if (!AR32.contains(BaseReg))
    return Error(Start, "bit-field memory base must be an address register");
  if (getLexer().isNot(AsmToken::RParen))
    return Error(getLexer().getLoc(), "expected ) after bit-field memory base");
  Parser.Lex();
  if (getLexer().isNot(AsmToken::LCurly))
    return Error(getLexer().getLoc(), "expected { before bit-field selectors");
  Parser.Lex();

  auto ParseSelector = [&](int64_t &Value) -> ParseStatus {
    parseOptionalToken(AsmToken::Hash);
    bool Negative = parseOptionalToken(AsmToken::Minus);
    if (getLexer().isNot(AsmToken::Integer))
      return Error(getLexer().getLoc(), "expected integer bit-field selector");
    int64_t Magnitude = Parser.getTok().getIntVal();
    Parser.Lex();
    // Selectors are at most five bits. Reject a literal that the signed token
    // value cannot represent instead of negating a wrapped value.
    if (Magnitude < 0 || Magnitude > 32)
      Value = Negative ? -33 : 33;
    else
      Value = Negative ? -Magnitude : Magnitude;
    return ParseStatus::Success;
  };

  int64_t Offset;
  Result = ParseSelector(Offset);
  if (!Result.isSuccess())
    return Result;
  if (Offset < 0 || Offset > 31)
    return Error(Start, "static bit-field offset must be in the range 0..31");
  if (getLexer().isNot(AsmToken::Colon))
    return Error(getLexer().getLoc(), "expected : between bit-field selectors");
  Parser.Lex();

  int64_t Width;
  Result = ParseSelector(Width);
  if (!Result.isSuccess())
    return Result;
  if (Width < 1 || Width > 32)
    return Error(Start, "static bit-field width must be in the range 1..32");
  if (getLexer().isNot(AsmToken::RCurly))
    return Error(getLexer().getLoc(), "expected } after bit-field selectors");
  Parser.Lex();

  M68kBitfieldStaticMemOp BitfieldStaticMemOp{
      BaseReg, DispExpr, Disp, static_cast<uint8_t>(Offset),
      static_cast<uint8_t>(Width == 32 ? 0 : Width)};
  Operands.push_back(M68kOperand::createBitfieldStaticMemOp(
      BitfieldStaticMemOp, Start, getLexer().getLoc()));
  return ParseStatus::Success;
}

ParseStatus M68kAsmParser::parseBitfieldStaticIndirectMemOp(
    OperandVector &Operands) {
  // Recognize (%An){static selectors} and Sun's An@{static selectors} form.
  // Keep these separate from d16(An), whose EA has a displacement word.
  const bool IsSunForm = getLexer().isNot(AsmToken::LParen);
  SmallVector<AsmToken, 6> Lookahead(6);
  size_t NumTokens = getLexer().peekTokens(Lookahead);
  size_t BraceIndex = 0;
  if (IsSunForm) {
    const bool HasPercent = getLexer().is(AsmToken::Percent);
    if (!HasPercent && !RegisterPrefixOptional.getValue() && !ParseSunSyntax)
      return ParseStatus::NoMatch;
    StringRef BaseName;
    const size_t AfterBaseIndex = HasPercent ? 1 : 0;
    if (HasPercent) {
      if (NumTokens == 0 || Lookahead[0].isNot(AsmToken::Identifier))
        return ParseStatus::NoMatch;
      BaseName = Lookahead[0].getString();
    } else {
      if (getLexer().isNot(AsmToken::Identifier))
        return ParseStatus::NoMatch;
      BaseName = getLexer().getTok().getString();
    }
    const bool HasEmbeddedAt = BaseName.ends_with("@");
    if (HasEmbeddedAt)
      BaseName = BaseName.drop_back();
    if (BaseName.empty())
      return ParseStatus::NoMatch;

    if (HasEmbeddedAt) {
      if (NumTokens <= AfterBaseIndex ||
          Lookahead[AfterBaseIndex].isNot(AsmToken::LCurly))
        return ParseStatus::NoMatch;
      BraceIndex = AfterBaseIndex;
    } else {
      if (NumTokens <= AfterBaseIndex + 1 ||
          Lookahead[AfterBaseIndex].isNot(AsmToken::At) ||
          Lookahead[AfterBaseIndex + 1].isNot(AsmToken::LCurly))
        return ParseStatus::NoMatch;
      BraceIndex = AfterBaseIndex + 1;
    }
  } else {
    if (NumTokens < 4 || Lookahead[0].isNot(AsmToken::Percent) ||
        Lookahead[1].isNot(AsmToken::Identifier) ||
        Lookahead[2].isNot(AsmToken::RParen) ||
        Lookahead[3].isNot(AsmToken::LCurly))
      return ParseStatus::NoMatch;
    BraceIndex = 3;
  }

  // Dynamic offset selectors belong to the dynamic operand matcher.
  if (NumTokens > BraceIndex + 1 &&
      (Lookahead[BraceIndex + 1].is(AsmToken::Percent) ||
       Lookahead[BraceIndex + 1].is(AsmToken::Identifier)))
    return ParseStatus::NoMatch;

  SMLoc Start = getLexer().getLoc();
  MCRegister BaseReg;
  if (IsSunForm) {
    if (getLexer().is(AsmToken::Percent))
      Parser.Lex();
    if (getLexer().isNot(AsmToken::Identifier))
      return Error(getLexer().getLoc(),
                   "expected address register in bit-field operand");
    StringRef RegisterName = getLexer().getTok().getString();
    const bool HasEmbeddedAt = RegisterName.ends_with("@");
    if (HasEmbeddedAt)
      RegisterName = RegisterName.drop_back();
    if (!parseRegisterName(BaseReg, getLexer().getLoc(), RegisterName))
      return Error(getLexer().getLoc(),
                   "expected address register in bit-field operand");
    Parser.Lex();
    if (!HasEmbeddedAt) {
      if (getLexer().isNot(AsmToken::At))
        return Error(getLexer().getLoc(), "expected @ after bit-field base");
      Parser.Lex();
    }
  } else {
    Parser.Lex(); // (
    ParseStatus Result = parseRegister(BaseReg);
    if (!Result.isSuccess())
      return Error(getLexer().getLoc(),
                   "expected address register in bit-field operand");
    if (getLexer().isNot(AsmToken::RParen))
      return Error(getLexer().getLoc(),
                   "expected ) after bit-field memory base");
    Parser.Lex();
  }
  const MCRegisterClass &AR32 = getM68kMCRegisterClass(M68k::AR32RegClassID);
  if (!AR32.contains(BaseReg))
    return Error(Start, "bit-field memory base must be an address register");
  if (getLexer().isNot(AsmToken::LCurly))
    return Error(getLexer().getLoc(), "expected { before bit-field selectors");
  Parser.Lex();

  auto ParseSelector = [&](int64_t &Value) -> ParseStatus {
    parseOptionalToken(AsmToken::Hash);
    bool Negative = parseOptionalToken(AsmToken::Minus);
    if (getLexer().isNot(AsmToken::Integer))
      return Error(getLexer().getLoc(), "expected integer bit-field selector");
    int64_t Magnitude = Parser.getTok().getIntVal();
    Parser.Lex();
    if (Magnitude < 0 || Magnitude > 32)
      Value = Negative ? -33 : 33;
    else
      Value = Negative ? -Magnitude : Magnitude;
    return ParseStatus::Success;
  };

  int64_t Offset;
  ParseStatus Result = ParseSelector(Offset);
  if (!Result.isSuccess())
    return Result;
  if (Offset < 0 || Offset > 31)
    return Error(Start, "static bit-field offset must be in the range 0..31");
  if (getLexer().isNot(AsmToken::Colon))
    return Error(getLexer().getLoc(), "expected : between bit-field selectors");
  Parser.Lex();

  int64_t Width;
  Result = ParseSelector(Width);
  if (!Result.isSuccess())
    return Result;
  if (Width < 1 || Width > 32)
    return Error(Start, "static bit-field width must be in the range 1..32");
  if (getLexer().isNot(AsmToken::RCurly))
    return Error(getLexer().getLoc(), "expected } after bit-field selectors");
  Parser.Lex();

  M68kBitfieldStaticIndirectMemOp BitfieldStaticIndirectMemOp{
      BaseReg, static_cast<uint8_t>(Offset),
      static_cast<uint8_t>(Width == 32 ? 0 : Width)};
  Operands.push_back(M68kOperand::createBitfieldStaticIndirectMemOp(
      BitfieldStaticIndirectMemOp, Start, getLexer().getLoc()));
  return ParseStatus::Success;
}

ParseStatus M68kAsmParser::parseBitfieldStaticRegOp(
    OperandVector &Operands) {
  // Static Dn sources are written Dn{offset:width}. Check the delimiter
  // before parsing the register so an ordinary data-register operand remains
  // available to every other matcher.
  AsmToken Lookahead[3];
  const bool HasPercent = getLexer().is(AsmToken::Percent);
  if (HasPercent) {
    size_t NumLookahead = getLexer().peekTokens(Lookahead);
    if (NumLookahead < 2 ||
        Lookahead[0].isNot(AsmToken::Identifier) ||
        Lookahead[1].isNot(AsmToken::LCurly))
      return ParseStatus::NoMatch;
    if (NumLookahead > 2 &&
        (Lookahead[2].is(AsmToken::Percent) ||
         Lookahead[2].is(AsmToken::Identifier)))
      return ParseStatus::NoMatch;
  } else {
    if ((!RegisterPrefixOptional.getValue() && !ParseSunSyntax) ||
        getLexer().isNot(AsmToken::Identifier) ||
        getLexer().peekTok().isNot(AsmToken::LCurly))
      return ParseStatus::NoMatch;
    size_t NumLookahead = getLexer().peekTokens(Lookahead);
    if (NumLookahead > 1 && Lookahead[1].is(AsmToken::Identifier))
      return ParseStatus::NoMatch;
  }

  SMLoc Start = getLexer().getLoc();
  MCRegister Reg;
  ParseStatus Result = parseRegister(Reg);
  if (!Result.isSuccess())
    return Result;
  const MCRegisterClass &DR32 = getM68kMCRegisterClass(M68k::DR32RegClassID);
  if (!DR32.contains(Reg))
    return Error(Start, "static bit-field source must be a data register");
  if (getLexer().isNot(AsmToken::LCurly))
    return Error(getLexer().getLoc(), "expected { before bit-field selectors");
  Parser.Lex();

  auto ParseSelector = [&](int64_t &Value) -> ParseStatus {
    parseOptionalToken(AsmToken::Hash);
    bool Negative = parseOptionalToken(AsmToken::Minus);
    if (getLexer().isNot(AsmToken::Integer))
      return Error(getLexer().getLoc(), "expected integer bit-field selector");
    int64_t Magnitude = Parser.getTok().getIntVal();
    Parser.Lex();
    if (Magnitude < 0 || Magnitude > 32)
      Value = Negative ? -33 : 33;
    else
      Value = Negative ? -Magnitude : Magnitude;
    return ParseStatus::Success;
  };

  int64_t Offset;
  Result = ParseSelector(Offset);
  if (!Result.isSuccess())
    return Result;
  if (Offset < 0 || Offset > 31)
    return Error(Start, "static bit-field offset must be in the range 0..31");
  if (getLexer().isNot(AsmToken::Colon))
    return Error(getLexer().getLoc(), "expected : between bit-field selectors");
  Parser.Lex();

  int64_t Width;
  Result = ParseSelector(Width);
  if (!Result.isSuccess())
    return Result;
  if (Width < 1 || Width > 32)
    return Error(Start, "static bit-field width must be in the range 1..32");
  if (getLexer().isNot(AsmToken::RCurly))
    return Error(getLexer().getLoc(), "expected } after bit-field selectors");
  Parser.Lex();

  M68kBitfieldStaticRegOp BitfieldStaticRegOp{
      Reg, static_cast<uint8_t>(Offset),
      static_cast<uint8_t>(Width == 32 ? 0 : Width)};
  Operands.push_back(M68kOperand::createBitfieldStaticRegOp(
      BitfieldStaticRegOp, Start, getLexer().getLoc()));
  return ParseStatus::Success;
}

ParseStatus M68kAsmParser::parseDRegPair(OperandVector &Operands) {
  // This operand class is also considered for ordinary MULU.L register
  // operands. Check for the pair delimiter before consuming anything so
  // those operands can fall back to the normal data-register matcher.
  if (getLexer().is(AsmToken::Percent)) {
    AsmToken Lookahead[2];
    if (getLexer().peekTokens(Lookahead) != 2 ||
        Lookahead[0].isNot(AsmToken::Identifier) ||
        Lookahead[1].isNot(AsmToken::Colon))
      return ParseStatus::NoMatch;
  } else {
    if ((!RegisterPrefixOptional.getValue() && !ParseSunSyntax) ||
        getLexer().isNot(AsmToken::Identifier) ||
        getLexer().peekTok().isNot(AsmToken::Colon))
      return ParseStatus::NoMatch;
  }

  SMLoc Start = getLexer().getLoc();
  MCRegister Dq, Dr;

  ParseStatus Result = parseRegister(Dq);
  if (!Result.isSuccess())
    return Result;

  assert(Parser.getTok().is(AsmToken::Colon) &&
         "lookahead confirmed a register-pair delimiter");
  Parser.Lex();

  Result = parseRegister(Dr);
  if (!Result.isSuccess())
    return Error(getLexer().getLoc(), "expected data register after :");

  const MCRegisterClass &DR32 = getM68kMCRegisterClass(M68k::DR32RegClassID);
  if (!DR32.contains(Dq) || !DR32.contains(Dr))
    return Error(Start, "register pair requires data registers");

  M68kMemOp Pair(M68kMemOp::Kind::RegPair);
  Pair.OuterReg = Dq;
  Pair.InnerReg = Dr;
  Operands.push_back(M68kOperand::createMemOp(
      Pair, Start, getLexer().getLoc()));
  return ParseStatus::Success;
}

static unsigned getFPURegisterMaskClass(StringRef RegisterName) {
  if (RegisterName.size() == 3 && RegisterName.starts_with_insensitive("fp") &&
      RegisterName[2] >= '0' && RegisterName[2] <= '7')
    return 1;
  if (RegisterName.equals_insensitive("fpc") ||
      RegisterName.equals_insensitive("fpcr") ||
      RegisterName.equals_insensitive("fps") ||
      RegisterName.equals_insensitive("fpsr") ||
      RegisterName.equals_insensitive("fpi") ||
      RegisterName.equals_insensitive("fpiar"))
    return 2;
  return 0;
}

static bool isSunAddressRegisterName(StringRef Name);

ParseStatus M68kAsmParser::parseMemOp(OperandVector &Operands) {
  SMLoc Start = getLexer().getLoc();
  bool IsPD = false;
  M68kMemOp MemOp;

  MemOp.AtLeast68020 = STI->hasFeature(M68k::FeatureISA20);
  MemOp.SunSyntax = false;
  MemOp.Scale = 1;
  MemOp.IndexLong = true;
  MemOp.DispSize = 0;

  // The original Sun/GNU dialect writes register-indirect addressing as
  // An@, An@+, An@-, and An@(disp,index). Parse that spelling before the
  // ordinary register parser can consume the base register by itself.
  ParseStatus SunResult = parseSunMemOp(Operands);
  if (!SunResult.isNoMatch())
    return SunResult;

  // Leave a leading FMOVEM mask for its dedicated parser. In Sun syntax a
  // bare register name is also a valid expression, so allowing the generic
  // memory parser to continue here would consume the mask as a symbol.
  const M68kOperand &Mnemonic =
      static_cast<const M68kOperand &>(*Operands.front());
  const bool IsFMovem = Mnemonic.isToken() &&
                        (Mnemonic.getToken().equals_insensitive("fmovem.l") ||
                         Mnemonic.getToken().equals_insensitive("fmovem.x"));
  if (IsFMovem) {
    StringRef RegisterName;
    if (getLexer().is(AsmToken::Percent)) {
      AsmToken Lookahead;
      if (getLexer().peekTokens(Lookahead) == 1 &&
          Lookahead.is(AsmToken::Identifier))
        RegisterName = Lookahead.getString();
    } else if ((RegisterPrefixOptional.getValue() || ParseSunSyntax) &&
               getLexer().is(AsmToken::Identifier)) {
      RegisterName = Parser.getTok().getString();
    }
    if (getFPURegisterMaskClass(RegisterName))
      return ParseStatus::NoMatch;
  }

  // GAS-style width suffixes disambiguate absolute addresses and make short
  // PC-relative relocations explicit.
  auto ParseDispSize = [&]() -> ParseStatus {
    if (getLexer().isNot(AsmToken::Colon))
      return ParseStatus::Success;

    Parser.Lex();
    if (getLexer().isNot(AsmToken::Identifier))
      return Error(getLexer().getLoc(), "expected b, w, or l after :");

    StringRef Width = Parser.getTok().getString();
    if (Width.equals_insensitive("b"))
      MemOp.DispSize = 8;
    else if (Width.equals_insensitive("w"))
      MemOp.DispSize = 16;
    else if (Width.equals_insensitive("l"))
      MemOp.DispSize = 32;
    else
      return Error(getLexer().getLoc(), "expected b, w, or l after :");
    Parser.Lex();
    return ParseStatus::Success;
  };

  // Check for a plain register or register mask.
  ParseStatus Result = parseRegOrMoveMask(Operands);
  if (!Result.isNoMatch())
    return Result;

  // Check for pre-decrement & outer displacement.
  bool HasDisplacement = false;
  if (getLexer().is(AsmToken::Minus) &&
      getLexer().peekTok().getKind() == AsmToken::LParen) {
    IsPD = true;
    Parser.Lex();
  } else if (isExpr()) {
    if (Parser.parseExpression(MemOp.OuterDisp))
      return ParseStatus::Failure;
    Result = ParseDispSize();
    if (!Result.isSuccess())
      return Result;
    HasDisplacement = true;
  }

  if (getLexer().isNot(AsmToken::LParen)) {
    if (HasDisplacement) {
      if (MemOp.DispSize == 8)
        return Error(Start, "absolute addresses require :w or :l");
      MemOp.Op = MemOp.DispSize == 16 ? M68kMemOp::Kind::AddrShort
                                     : MemOp.DispSize == 32
                                           ? M68kMemOp::Kind::AddrLong
                                           : M68kMemOp::Kind::Addr;
      Operands.push_back(
          M68kOperand::createMemOp(MemOp, Start, getLexer().getLoc()));
      return ParseStatus::Success;
    }
    if (IsPD)
      return Error(getLexer().getLoc(), "expected (");

    return ParseStatus::NoMatch;
  }
  Parser.Lex();

  // A bare address-register name in parentheses was not accepted as an
  // absolute symbol before grouped expressions were recognized. Preserve
  // that ambiguity; use the explicit register spelling for indirect mode.
  if (!HasDisplacement && getLexer().is(AsmToken::Identifier) &&
      isSunAddressRegisterName(getLexer().getTok().getString())) {
    AsmToken Lookahead;
    if (getLexer().peekTokens(Lookahead) == 1 &&
        Lookahead.is(AsmToken::RParen))
      return Error(getLexer().getLoc(), "expected register");
  }

  // Check for constant dereference & MIT-style displacement
  if (!HasDisplacement &&
      (isExpr() || getLexer().is(AsmToken::LParen))) {
    if (Parser.parseExpression(MemOp.OuterDisp))
      return ParseStatus::Failure;
    if (IsPD)
      return Error(Start, "pre-decrement requires a register");
    Result = ParseDispSize();
    if (!Result.isSuccess())
      return Result;
    HasDisplacement = true;

    // If we're not followed by a comma, we're a constant dereference.
    if (getLexer().isNot(AsmToken::Comma)) {
      if (getLexer().isNot(AsmToken::RParen))
        return Error(getLexer().getLoc(), "expected )");
      Parser.Lex();
      if (MemOp.DispSize == 8)
        return Error(Start, "absolute addresses require :w or :l");
      MemOp.Op = MemOp.DispSize == 16 ? M68kMemOp::Kind::AddrShort
                                     : MemOp.DispSize == 32
                                           ? M68kMemOp::Kind::AddrLong
                                           : M68kMemOp::Kind::Addr;
      Operands.push_back(
          M68kOperand::createMemOp(MemOp, Start, getLexer().getLoc()));
      return ParseStatus::Success;
    }

    Parser.Lex();
  }

  Result = parseRegister(MemOp.OuterReg);
  if (Result.isFailure())
    return ParseStatus::Failure;

  if (!Result.isSuccess())
    return Error(getLexer().getLoc(), "expected register");

  bool HasIndex = false;
  // Check for Index.
  if (Parser.getTok().is(AsmToken::Comma)) {
    Parser.Lex();

    Result = parseRegister(MemOp.InnerReg, /*WithSizeSuffix=*/true);
    if (Result.isFailure())
      return Result;

    if (Result.isNoMatch())
      return Error(getLexer().getLoc(), "expected register");
    HasIndex = true;

    if (getM68kMCRegisterClass(M68k::XR16RegClassID)
            .contains(MemOp.InnerReg)) {
      MemOp.IndexLong = false;
      if (MemOp.OuterReg != M68k::PC)
        MemOp.InnerReg = MRI->getMatchingSuperReg(
            MemOp.InnerReg, M68k::MxSubRegIndex16Lo,
            &getM68kMCRegisterClass(M68k::XR32RegClassID));
    }

    // Parse the scale
    if (Parser.getTok().is(AsmToken::Star)) {
      const auto &ScaleTok = Parser.Lex();
      if (ScaleTok.isNot(AsmToken::Integer))
        return Error(getLexer().getLoc(), "expected scale");
      int64_t ScaleVal = ScaleTok.getIntVal();
      if (ScaleVal < 1 || ScaleVal > 8 || !isPowerOf2_32(ScaleVal))
        return Error(ScaleTok.getLoc(), "expected scale to be 1, 2, 4, or 8");
      if (ScaleVal != 1 && !MemOp.AtLeast68020)
        return Error(ScaleTok.getLoc(),
                     "scale other than 1 requires M68020");
      MemOp.Scale = static_cast<uint8_t>(ScaleVal);
      Parser.Lex();
    }

    // TODO: parse the inner displacement.
    MemOp.InnerDisp = MCConstantExpr::create(0, Parser.getContext(), true, 4);
  }

  if (Parser.getTok().isNot(AsmToken::RParen))
    return Error(getLexer().getLoc(), "expected )");
  Parser.Lex();

  bool IsPI = false;
  if (!IsPD && Parser.getTok().is(AsmToken::Plus)) {
    Parser.Lex();
    IsPI = true;
  }

  SMLoc End = getLexer().getLoc();

  unsigned OpCount = IsPD + IsPI + (HasIndex || HasDisplacement);
  if (OpCount > 1)
    return Error(Start, "only one of post-increment, pre-decrement or "
                        "displacement can be used");

  if (IsPD) {
    MemOp.Op = M68kMemOp::Kind::RegPreDecrement;
  } else if (IsPI) {
    MemOp.Op = M68kMemOp::Kind::RegPostIncrement;
  } else if (HasIndex) {
    MemOp.Op = M68kMemOp::Kind::RegIndirectDisplacementIndex;
    if (!HasDisplacement)
      MemOp.OuterDisp = MCConstantExpr::create(0, Parser.getContext());
  } else if (HasDisplacement) {
    MemOp.Op = M68kMemOp::Kind::RegIndirectDisplacement;
  } else {
    MemOp.Op = M68kMemOp::Kind::RegIndirect;
  }

  Operands.push_back(M68kOperand::createMemOp(MemOp, Start, End));
  return ParseStatus::Success;
}

static bool isSunAddressRegisterName(StringRef Name) {
  return Name.equals_insensitive("sp") || Name.equals_insensitive("fp") ||
         Name.equals_insensitive("pc") ||
         (Name.size() == 2 && toLower(Name[0]) == 'a' && Name[1] >= '0' &&
          Name[1] <= '7');
}

static bool isSunAddressAtIdentifier(StringRef Name) {
  return Name.ends_with("@") &&
         isSunAddressRegisterName(Name.drop_back());
}

ParseStatus M68kAsmParser::parseSunMemOp(OperandVector &Operands) {
  const bool HasPercent = getLexer().is(AsmToken::Percent);
  AsmToken Lookahead[2];
  unsigned NumTokens = getLexer().peekTokens(Lookahead);
  bool HasEmbeddedAt = false;
  if (HasPercent) {
    if (NumTokens < 1 || Lookahead[0].isNot(AsmToken::Identifier))
      return ParseStatus::NoMatch;
    HasEmbeddedAt = isSunAddressAtIdentifier(Lookahead[0].getString());
    if (!HasEmbeddedAt &&
        (NumTokens < 2 ||
         !isSunAddressRegisterName(Lookahead[0].getString()) ||
         Lookahead[1].isNot(AsmToken::At)))
      return ParseStatus::NoMatch;
  } else if (getLexer().isNot(AsmToken::Identifier)) {
    return ParseStatus::NoMatch;
  } else {
    HasEmbeddedAt = isSunAddressAtIdentifier(getLexer().getTok().getString());
    if (!HasEmbeddedAt &&
        (!isSunAddressRegisterName(getLexer().getTok().getString()) ||
         NumTokens < 1 || Lookahead[0].isNot(AsmToken::At)))
      return ParseStatus::NoMatch;
  }

  SMLoc Start = getLexer().getLoc();
  M68kMemOp MemOp;
  MemOp.AtLeast68020 = STI->hasFeature(M68k::FeatureISA20);
  MemOp.SunSyntax = true;
  MemOp.Scale = 1;
  MemOp.IndexLong = true;
  MemOp.DispSize = 0;

  ParseStatus Result = ParseStatus::Success;
  if (HasEmbeddedAt) {
    if (HasPercent)
      Parser.Lex(); // %
    StringRef RegisterName = getLexer().getTok().getString();
    if (!parseRegisterName(MemOp.OuterReg, getLexer().getLoc(),
                           RegisterName.drop_back()))
      return Error(getLexer().getLoc(), "expected address register");
    Parser.Lex(); // address register and @
  } else {
    Result = parseRegister(MemOp.OuterReg);
    if (!Result.isSuccess())
      return Result;
  }

  if (!M68k::AR32RegClass.contains(MemOp.OuterReg) &&
      MemOp.OuterReg != M68k::PC)
    return Error(
        Start,
        "Sun-style indirect addressing requires an address register or pc");

  if (!HasEmbeddedAt) {
    assert(getLexer().is(AsmToken::At));
    Parser.Lex(); // @
  }

  bool IsPD = false;
  bool IsPI = false;
  bool HasDisplacement = false;
  bool HasIndex = false;

  if (getLexer().is(AsmToken::Minus)) {
    Parser.Lex();
    IsPD = true;
  } else if (getLexer().is(AsmToken::Plus)) {
    Parser.Lex();
    IsPI = true;
  } else if (getLexer().is(AsmToken::LParen)) {
    Parser.Lex(); // (

    auto ParseDispSize = [&]() -> ParseStatus {
      if (getLexer().isNot(AsmToken::Colon))
        return ParseStatus::Success;

      Parser.Lex();
      if (getLexer().isNot(AsmToken::Identifier))
        return Error(getLexer().getLoc(), "expected b, w, or l after :");

      StringRef Width = Parser.getTok().getString();
      if (Width.equals_insensitive("b"))
        MemOp.DispSize = 8;
      else if (Width.equals_insensitive("w"))
        MemOp.DispSize = 16;
      else if (Width.equals_insensitive("l"))
        MemOp.DispSize = 32;
      else
        return Error(getLexer().getLoc(), "expected b, w, or l after :");
      Parser.Lex();
      return ParseStatus::Success;
    };

    // A register index can appear without a comma or displacement in Sun
    // syntax, as in An@(d0), An@(d0:w), or An@(d0:w:4). Distinguish those
    // forms from a symbol displacement before isExpr(), which also accepts
    // every identifier.
    bool HasBareIndex = false;
    if (getLexer().is(AsmToken::Identifier)) {
      StringRef Name = getLexer().getTok().getString();
      bool IsGeneralRegister =
          Name.size() == 2 && (toLower(Name[0]) == 'd' ||
                               toLower(Name[0]) == 'a') &&
          Name[1] >= '0' && Name[1] <= '7';
      AsmToken IndexSuffix[4];
      unsigned NumSuffixTokens = getLexer().peekTokens(IndexSuffix);
      bool HasWidth =
          NumSuffixTokens >= 2 && IndexSuffix[0].is(AsmToken::Colon) &&
          IndexSuffix[1].is(AsmToken::Identifier) &&
          (IndexSuffix[1].getString().equals_insensitive("w") ||
           IndexSuffix[1].getString().equals_insensitive("l"));
      HasBareIndex =
          IsGeneralRegister &&
          ((NumSuffixTokens >= 1 && IndexSuffix[0].is(AsmToken::RParen)) ||
           (HasWidth && NumSuffixTokens >= 3 &&
            (IndexSuffix[2].is(AsmToken::RParen) ||
             (NumSuffixTokens >= 4 &&
              IndexSuffix[2].is(AsmToken::Colon) &&
              IndexSuffix[3].is(AsmToken::Integer)))));
    }

    if (HasBareIndex) {
      Result = parseRegister(MemOp.InnerReg);
      if (!Result.isSuccess())
        return Error(getLexer().getLoc(), "expected index register");
      HasIndex = true;
    } else if (isExpr() || getLexer().is(AsmToken::LParen)) {
      if (Parser.parseExpression(MemOp.OuterDisp))
        return ParseStatus::Failure;
      Result = ParseDispSize();
      if (!Result.isSuccess())
        return Result;
      HasDisplacement = true;
    }

    if (getLexer().is(AsmToken::Comma)) {
      Parser.Lex();

      Result = parseRegister(MemOp.InnerReg, /*WithSizeSuffix=*/true);
      if (!Result.isSuccess())
        return Error(getLexer().getLoc(), "expected index register");
      HasIndex = true;
    }

    if (HasIndex) {
      if (getM68kMCRegisterClass(M68k::XR16RegClassID)
              .contains(MemOp.InnerReg)) {
        MemOp.IndexLong = false;
        if (MemOp.OuterReg != M68k::PC)
          MemOp.InnerReg = MRI->getMatchingSuperReg(
              MemOp.InnerReg, M68k::MxSubRegIndex16Lo,
              &getM68kMCRegisterClass(M68k::XR32RegClassID));
      }

      // The Sun spelling uses :w/:l for index width and :2/:4/:8 for scale.
      if (getLexer().is(AsmToken::Colon)) {
        Parser.Lex();
        if (getLexer().isNot(AsmToken::Identifier))
          return Error(getLexer().getLoc(), "expected w or l after index :");

        StringRef Width = Parser.getTok().getString();
        if (Width.equals_insensitive("w")) {
          MemOp.IndexLong = false;
          if (getM68kMCRegisterClass(M68k::XR32RegClassID)
                  .contains(MemOp.InnerReg) &&
              MemOp.OuterReg != M68k::PC)
            MemOp.InnerReg =
                MRI->getSubReg(MemOp.InnerReg, M68k::MxSubRegIndex16Lo);
        } else if (Width.equals_insensitive("l")) {
          MemOp.IndexLong = true;
          if (getM68kMCRegisterClass(M68k::XR16RegClassID)
                  .contains(MemOp.InnerReg))
            MemOp.InnerReg = MRI->getMatchingSuperReg(
                MemOp.InnerReg, M68k::MxSubRegIndex16Lo,
                &getM68kMCRegisterClass(M68k::XR32RegClassID));
        } else {
          return Error(getLexer().getLoc(), "expected w or l after index :");
        }
        Parser.Lex();
      }

      if (getLexer().is(AsmToken::Star) || getLexer().is(AsmToken::Colon)) {
        Parser.Lex();
        if (getLexer().isNot(AsmToken::Integer))
          return Error(getLexer().getLoc(), "expected scale");
        int64_t ScaleVal = Parser.getTok().getIntVal();
        if (ScaleVal < 1 || ScaleVal > 8 || !isPowerOf2_32(ScaleVal))
          return Error(getLexer().getLoc(),
                       "expected scale to be 1, 2, 4, or 8");
        if (ScaleVal != 1 && !MemOp.AtLeast68020)
          return Error(getLexer().getLoc(),
                       "scale other than 1 requires M68020");
        MemOp.Scale = static_cast<uint8_t>(ScaleVal);
        Parser.Lex();
      }

      MemOp.InnerDisp = MCConstantExpr::create(0, Parser.getContext(), true, 4);
    }

    if (getLexer().isNot(AsmToken::RParen))
      return Error(getLexer().getLoc(), "expected ) after Sun-style operand");
    Parser.Lex();
  }

  if (getLexer().is(AsmToken::Plus) || getLexer().is(AsmToken::Minus))
    return Error(getLexer().getLoc(),
                 "post-increment and pre-decrement follow @ directly");

  SMLoc End = getLexer().getLoc();
  if (IsPD) {
    MemOp.Op = M68kMemOp::Kind::RegPreDecrement;
  } else if (IsPI) {
    MemOp.Op = M68kMemOp::Kind::RegPostIncrement;
  } else if (HasIndex) {
    MemOp.Op = M68kMemOp::Kind::RegIndirectDisplacementIndex;
    if (!HasDisplacement)
      MemOp.OuterDisp = MCConstantExpr::create(0, Parser.getContext());
  } else if (HasDisplacement) {
    MemOp.Op = M68kMemOp::Kind::RegIndirectDisplacement;
  } else {
    MemOp.Op = M68kMemOp::Kind::RegIndirect;
  }

  // PC brief-index operands use a 32-bit MC register plus a separate size
  // bit, while full-format operands select the word or long index through
  // their register class. Keep the brief representation for explicit :b or
  // a resolved signed-byte default displacement; convert a word index when
  // the source requires the full-format path.
  if (HasIndex && MemOp.OuterReg == M68k::PC && !MemOp.IndexLong &&
      getM68kMCRegisterClass(M68k::XR32RegClassID)
          .contains(MemOp.InnerReg)) {
    bool NeedsFullFormat = MemOp.DispSize == 16 || MemOp.DispSize == 32;
    if (!NeedsFullFormat && MemOp.AtLeast68020 && MemOp.DispSize != 8) {
      int64_t Value;
      NeedsFullFormat = !MemOp.OuterDisp->evaluateAsAbsolute(Value) ||
                        !isInt<8>(Value);
    }
    if (NeedsFullFormat)
      MemOp.InnerReg =
          MRI->getSubReg(MemOp.InnerReg, M68k::MxSubRegIndex16Lo);
  }

  Operands.push_back(M68kOperand::createMemOp(MemOp, Start, End));
  return ParseStatus::Success;
}

ParseStatus M68kAsmParser::parseRegOrMoveMask(OperandVector &Operands) {
  if (getLexer().is(AsmToken::Hash)) {
    const M68kOperand &Mnemonic =
        static_cast<const M68kOperand &>(*Operands.front());
    if (!Mnemonic.isToken() ||
        !Mnemonic.getToken().starts_with_insensitive("movem."))
      return ParseStatus::NoMatch;

    SMLoc Start = getLexer().getLoc();
    Parser.Lex();

    const MCExpr *Expr;
    SMLoc End;
    if (Parser.parseExpression(Expr, End))
      return ParseStatus::Failure;

    int64_t Value;
    if (!Expr->evaluateAsAbsolute(Value) || !isUInt<16>(Value))
      return Error(Start, "expected a 16-bit MOVEM mask");

    M68kMemOp MemOp(M68kMemOp::Kind::RegMask);
    MemOp.RegMask = static_cast<uint16_t>(Value);
    MemOp.IsLiteralMask = true;
    Operands.push_back(M68kOperand::createMemOp(MemOp, Start, End));
    return ParseStatus::Success;
  }

  // The generic memory-operand parser is also tried for FMOVEM operands.
  // Defer FPU register masks to their dedicated parsers instead of treating
  // them as ordinary registers. Sun syntax can omit the register prefix, so
  // inspect both the prefixed and bare forms here.
  const M68kOperand &Mnemonic =
      static_cast<const M68kOperand &>(*Operands.front());
  const bool IsFMovem = Mnemonic.isToken() &&
                        (Mnemonic.getToken().equals_insensitive("fmovem.l") ||
                         Mnemonic.getToken().equals_insensitive("fmovem.x"));
  const bool HasPercent = getLexer().is(AsmToken::Percent);
  if (HasPercent || ((RegisterPrefixOptional.getValue() || ParseSunSyntax) &&
                     getLexer().is(AsmToken::Identifier))) {
    AsmToken Lookahead[2];
    size_t NumLookahead = getLexer().peekTokens(Lookahead);
    StringRef RegisterName;
    bool IsFPURegisterMask = false;
    if (HasPercent) {
      if (NumLookahead >= 2 && Lookahead[0].is(AsmToken::Identifier)) {
        RegisterName = Lookahead[0].getString();
        IsFPURegisterMask = Lookahead[1].is(AsmToken::Minus) ||
                            Lookahead[1].is(AsmToken::Slash);
      }
    } else {
      RegisterName = Parser.getTok().getString();
      IsFPURegisterMask =
          NumLookahead >= 1 && (Lookahead[0].is(AsmToken::Minus) ||
                                Lookahead[0].is(AsmToken::Slash));
    }

    bool IsFPURegister = getFPURegisterMaskClass(RegisterName);
    if ((IsFMovem && IsFPURegister) || (IsFPURegister && IsFPURegisterMask))
      return ParseStatus::NoMatch;
  }

  SMLoc Start = getLexer().getLoc();
  M68kMemOp MemOp(M68kMemOp::Kind::RegMask);
  MemOp.RegMask = 0;

  for (;;) {
    bool IsFirstRegister =
        (MemOp.Op == M68kMemOp::Kind::RegMask) && (MemOp.RegMask == 0);

    MCRegister FirstRegister;
    ParseStatus Result = parseRegister(FirstRegister);
    if (IsFirstRegister && Result.isNoMatch())
      return ParseStatus::NoMatch;
    if (!Result.isSuccess())
      return Error(getLexer().getLoc(), "expected start register");

    MCRegister LastRegister = FirstRegister;
    if (parseOptionalToken(AsmToken::Minus)) {
      Result = parseRegister(LastRegister);
      if (!Result.isSuccess())
        return Error(getLexer().getLoc(), "expected end register");
    }

    unsigned FirstRegisterIndex = getRegisterIndex(FirstRegister);
    unsigned LastRegisterIndex = getRegisterIndex(LastRegister);

    if (IsFirstRegister && (FirstRegister == LastRegister)) {
      // First register range is a single register, simplify to just Reg
      // so that it matches more operands.
      MemOp.Op = M68kMemOp::Kind::Reg;
      MemOp.OuterReg = FirstRegister;
    } else {
      if (MemOp.Op == M68kMemOp::Kind::Reg) {
        // This is the second register being specified - expand the Reg operand
        // into a mask first.
        MemOp.Op = M68kMemOp::Kind::RegMask;
        unsigned RegisterIndex = getRegisterIndex(MemOp.OuterReg);
        if (RegisterIndex >= 16)
          return Error(getLexer().getLoc(),
                       "special registers cannot be used in register masks");
        MemOp.RegMask = 1U << RegisterIndex;
      }

      if ((FirstRegisterIndex >= 16) || (LastRegisterIndex >= 16))
        return Error(getLexer().getLoc(),
                     "special registers cannot be used in register masks");

      if (FirstRegisterIndex > LastRegisterIndex)
        return Error(getLexer().getLoc(), "invalid register range");

      unsigned NumNewBits = LastRegisterIndex - FirstRegisterIndex + 1;
      uint16_t NewMaskBits = ((1U << NumNewBits) - 1) << FirstRegisterIndex;

      if (NewMaskBits & MemOp.RegMask)
        return Error(getLexer().getLoc(), "conflicting masked registers");

      MemOp.RegMask |= NewMaskBits;
    }

    if (!parseOptionalToken(AsmToken::Slash))
      break;
  }

  Operands.push_back(
      M68kOperand::createMemOp(MemOp, Start, getLexer().getLoc()));
  return ParseStatus::Success;
}

ParseStatus M68kAsmParser::parseFPURegisterMask(OperandVector &Operands,
                                                bool ControlRegisters) {
  SMLoc Start = getLexer().getLoc();
  M68kMemOp MemOp(M68kMemOp::Kind::RegMask);
  MemOp.RegMask = 0;

  if (getLexer().is(AsmToken::Hash)) {
    Parser.Lex();
    SMLoc End;
    const MCExpr *Expr;
    if (Parser.parseExpression(Expr, End))
      return ParseStatus::Failure;

    int64_t Value;
    unsigned Max = ControlRegisters ? 0x7 : 0xff;
    if (!Expr->evaluateAsAbsolute(Value) || Value < 0 ||
        static_cast<uint64_t>(Value) > Max || (ControlRegisters && Value == 0))
      return Error(Start, ControlRegisters
                              ? "expected a nonempty 3-bit FPU control mask"
                              : "expected an 8-bit FPU register mask");
    MemOp.RegMask = Value;
    Operands.push_back(M68kOperand::createMemOp(MemOp, Start, End));
    return ParseStatus::Success;
  }

  auto getIndex = [ControlRegisters](MCRegister Reg, unsigned &Index) {
    if (!ControlRegisters) {
      if (Reg >= M68k::FP0 && Reg <= M68k::FP7) {
        Index = Reg - M68k::FP0;
        return true;
      }
      return false;
    }

    // Use textual control-register order; the encoded mask assigns bit 2 to
    // FPCR, bit 1 to FPSR, and bit 0 to FPIAR.
    switch (Reg) {
    case M68k::FPC:
      Index = 0;
      return true;
    case M68k::FPS:
      Index = 1;
      return true;
    case M68k::FPIAR:
      Index = 2;
      return true;
    default:
      return false;
    }
  };

  for (;;) {
    MCRegister FirstRegister;
    ParseStatus Result = parseRegister(FirstRegister);
    if (Result.isNoMatch()) {
      if (MemOp.RegMask == 0)
        return ParseStatus::NoMatch;
      return Error(getLexer().getLoc(), "expected floating-point register");
    }
    if (!Result.isSuccess())
      return Result;

    unsigned FirstIndex;
    if (!getIndex(FirstRegister, FirstIndex))
      return Error(getLexer().getLoc(),
                   ControlRegisters
                       ? "expected FPCR, FPSR, or FPIAR register"
                       : "expected FP data register FP0 through FP7");

    unsigned LastIndex = FirstIndex;
    if (parseOptionalToken(AsmToken::Minus)) {
      MCRegister LastRegister;
      Result = parseRegister(LastRegister);
      if (!Result.isSuccess())
        return Error(getLexer().getLoc(),
                     "expected end register in floating-point mask");
      if (!getIndex(LastRegister, LastIndex))
        return Error(getLexer().getLoc(),
                     "register range crosses floating-point register classes");
      if (FirstIndex > LastIndex)
        return Error(getLexer().getLoc(),
                     "invalid floating-point register range");
    }

    for (unsigned Index = FirstIndex; Index <= LastIndex; ++Index) {
      unsigned Bit = ControlRegisters ? 2 - Index : Index;
      uint16_t NewBit = 1U << Bit;
      if (MemOp.RegMask & NewBit)
        return Error(getLexer().getLoc(), "conflicting masked registers");
      MemOp.RegMask |= NewBit;
    }

    if (!parseOptionalToken(AsmToken::Slash))
      break;
  }

  Operands.push_back(
      M68kOperand::createMemOp(MemOp, Start, getLexer().getLoc()));
  return ParseStatus::Success;
}

ParseStatus M68kAsmParser::parseFPMoveMask(OperandVector &Operands) {
  // A Dn in this position selects the dynamic FMOVEM.X operand, whose value
  // is encoded as a register number rather than as the static FP mask. Let
  // the normal data-register operand parser handle it without consuming it.
  StringRef RegisterName;
  if (getLexer().is(AsmToken::Percent)) {
    AsmToken Lookahead[2];
    if (getLexer().peekTokens(Lookahead) >= 2 &&
        Lookahead[0].is(AsmToken::Identifier))
      RegisterName = Lookahead[0].getString();
  } else if ((RegisterPrefixOptional.getValue() || ParseSunSyntax) &&
             getLexer().is(AsmToken::Identifier)) {
    RegisterName = Parser.getTok().getString();
  }
  if (RegisterName.size() == 2 &&
      toLower(RegisterName.front()) == 'd' && RegisterName[1] >= '0' &&
      RegisterName[1] <= '7')
    return ParseStatus::NoMatch;

  return parseFPURegisterMask(Operands, /*ControlRegisters=*/false);
}

ParseStatus M68kAsmParser::parseFPUControlMask(OperandVector &Operands) {
  return parseFPURegisterMask(Operands, /*ControlRegisters=*/true);
}

static StringRef getLegacyMnemonic(StringRef Name, SmallString<16> &Storage) {
  if (Name.equals_insensitive("link"))
    return "link.w";
  if (Name.equals_insensitive("movb"))
    return "move.b";
  if (Name.equals_insensitive("movw"))
    return "move.w";
  if (Name.equals_insensitive("movl"))
    return "move.l";
  if (Name.equals_insensitive("movq") || Name.equals_insensitive("movql") ||
      Name.equals_insensitive("moveql") || Name.equals_insensitive("moveq.l"))
    return "moveq";
  if (Name.equals_insensitive("moval"))
    return "movea.l";
  if (Name.equals_insensitive("movaw"))
    return "movea.w";
  if (Name.equals_insensitive("movml"))
    return "movem.l";
  if (Name.equals_insensitive("movmw"))
    return "movem.w";
  if (Name.equals_insensitive("movc"))
    return "movec";
  if (Name.equals_insensitive("movsb"))
    return "moves.b";
  if (Name.equals_insensitive("movsw"))
    return "moves.w";
  if (Name.equals_insensitive("movsl"))
    return "moves.l";
  if (Name.equals_insensitive("movpl") || Name.equals_insensitive("movepl"))
    return "movep.l";
  if (Name.equals_insensitive("movpw") || Name.equals_insensitive("movepw"))
    return "movep.w";
  if (Name.equals_insensitive("fmoved"))
    return "fmove.d";
  if (Name.equals_insensitive("fmoveb"))
    return "fmove.b";
  if (Name.equals_insensitive("fmovew"))
    return "fmove.w";
  if (Name.equals_insensitive("fmovel"))
    return "fmove.l";
  if (Name.equals_insensitive("fmoves"))
    return "fmove.s";
  if (Name.equals_insensitive("fmovex"))
    return "fmove.x";
  if (Name.equals_insensitive("ftstx"))
    return "ftst.x";
  if (Name.equals_insensitive("fnegx"))
    return "fneg.x";
  if (Name.equals_insensitive("fmovecrx"))
    return "fmovecr.x";
  if (Name.equals_insensitive("fadds"))
    return "fadd.s";
  if (Name.equals_insensitive("faddd"))
    return "fadd.d";
  if (Name.equals_insensitive("faddx"))
    return "fadd.x";
  if (Name.equals_insensitive("fsubs"))
    return "fsub.s";
  if (Name.equals_insensitive("fsubd"))
    return "fsub.d";
  if (Name.equals_insensitive("fsubx"))
    return "fsub.x";
  if (Name.equals_insensitive("fmulx"))
    return "fmul.x";
  if (Name.equals_insensitive("fdivx"))
    return "fdiv.x";
  if (Name.equals_insensitive("fcmpx"))
    return "fcmp.x";
  if (Name.equals_insensitive("fmovemx"))
    return "fmovem.x";
  if (Name.equals_insensitive("fmoveml"))
    return "fmovem.l";
  if (Name.equals_insensitive("bsr"))
    return "bsr.w";

  static constexpr StringLiteral BranchSuffixes[] = {
      "cc", "cs", "eq", "ge", "gt", "hi", "le",
      "ls", "lt", "mi", "ne", "pl", "vc", "vs"};
  if (Name.starts_with_insensitive("j")) {
    StringRef Suffix = Name.drop_front();
    if (Suffix.equals_insensitive("ra") || Suffix.equals_insensitive("ras"))
      return "bra";
    if (Suffix.equals_insensitive("bsrs"))
      return "bsr.w";

    auto IsBranchSuffix = [&](StringRef Candidate) {
      for (StringRef BranchSuffix : BranchSuffixes) {
        if (Candidate.equals_insensitive(BranchSuffix)) {
          Storage = "b";
          for (char C : Candidate)
            Storage.push_back(toLower(C));
          return true;
        }
      }
      return false;
    };

    // Conditions ending in s, such as vs, are complete aliases before another
    // trailing s is interpreted as a legacy suffix.
    if (IsBranchSuffix(Suffix) ||
        (Suffix.ends_with_insensitive("s") &&
         IsBranchSuffix(Suffix.drop_back())))
      return Storage;
  }

  if (Name.size() < 2)
    return StringRef();

  StringRef Stem = Name.drop_back();
  static constexpr StringLiteral ShortBranches[] = {
      "bcc", "bcs", "beq", "bge", "bgt", "bhi", "ble", "bls",
      "blt", "bmi", "bne", "bpl", "bra", "bsr", "bvc", "bvs"};
  if (Name.ends_with_insensitive("s")) {
    for (StringRef Branch : ShortBranches) {
      if (Stem.equals_insensitive(Branch))
        return Branch.equals_insensitive("bsr") ? "bsr.w" : Branch;
    }
  }

  char Size = Name.back();
  if (Size != 'b' && Size != 'B' && Size != 'w' && Size != 'W' && Size != 'l' &&
      Size != 'L')
    return StringRef();

  static constexpr StringLiteral SizeSuffixedMnemonics[] = {
      "add",  "adda", "addi", "addq",  "addx",  "and",   "andi",  "asl",
      "asr",  "cas",  "cas2", "chk",   "chk2",  "clr",   "cmp",   "cmp2",
      "cmpa", "cmpi", "cmpm", "divs",  "divu",  "eor",   "eori",  "ext",
      "extb", "fadd", "fcmp", "fsub", "lsl",   "lsr",   "move",  "movea",
      "movem",
      "movep", "moves", "muls",
      "mulu", "neg",  "negx", "not",   "or",    "ori",   "rol",   "ror",
      "roxl", "roxr", "sub",  "suba",  "subi",  "subq",  "subx",  "tst"};
  for (StringRef SupportedStem : SizeSuffixedMnemonics) {
    if (!Stem.equals_insensitive(SupportedStem))
      continue;
    Storage.clear();
    for (char C : Stem)
      Storage.push_back(toLower(C));
    Storage.push_back('.');
    Storage.push_back(toLower(Size));
    return Storage;
  }
  return StringRef();
}

static char getLegacySizeSuffix(StringRef Name, StringRef Stem) {
  if (Name.size() != Stem.size() + 1 ||
      !Name.drop_back().equals_insensitive(Stem))
    return 0;

  char Size = toLower(Name.back());
  return Size == 'b' || Size == 'w' || Size == 'l' ? Size : 0;
}

ParseStatus M68kAsmParser::parseDirective(AsmToken DirectiveID) {
  StringRef Name = DirectiveID.getString();
  if (Name.equals_insensitive(".even")) {
    if (Parser.parseEOL())
      return ParseStatus::Failure;

    getStreamer().emitValueToAlignment(Align(2), /*Fill=*/0,
                                       /*ValueSize=*/1, /*MaxBytesToEmit=*/0);
    return ParseStatus::Success;
  }

  if (!Name.equals_insensitive(".word"))
    return ParseStatus::NoMatch;

  bool Failed = Parser.parseMany([&]() {
    const MCExpr *Value;
    SMLoc ExprLoc = getLexer().getLoc();
    if (parseDataExpr(Value))
      return true;

    if (const auto *Constant = dyn_cast<MCConstantExpr>(Value)) {
      int64_t IntValue = Constant->getValue();
      if (!isUIntN(16, static_cast<uint64_t>(IntValue)) &&
          !isIntN(16, IntValue))
        return Error(ExprLoc, "out of range literal value");
      getStreamer().emitIntValue(static_cast<uint64_t>(IntValue), 2);
    } else {
      getStreamer().emitValue(Value, 2, ExprLoc);
    }
    return false;
  });
  return Failed ? ParseStatus::Failure : ParseStatus::Success;
}

void M68kAsmParser::eatComma() {
  if (Parser.getTok().is(AsmToken::Comma)) {
    Parser.Lex();
  }
}

bool M68kAsmParser::parseInstruction(ParseInstructionInfo &Info, StringRef Name,
                                     SMLoc NameLoc, OperandVector &Operands) {
  SMLoc Start = getLexer().getLoc();
  StringRef OperandMnemonic = Name;
  LegacyMnemonicStorage.clear();
  const bool IsLegacySunFMovem = Name.equals_insensitive("fmovem");
  const bool IsLegacyFPUnaryInPlace = Name.equals_insensitive("fsqrtx") ||
                                     Name.equals_insensitive("fabsx") ||
                                     Name.equals_insensitive("fnegx");
  int FPMaskClass = 0;
  if (IsLegacySunFMovem) {
    // GAS chooses FMOVEM's format from the register class in its mask. Find
    // the two top-level operands without looking through this statement's
    // EndOfStatement: adjacent FMOVEM instructions may use different masks.
    // peekTokens has no size limit, so grow until the statement boundary or
    // EOF rather than truncating long register lists.
    SmallVector<AsmToken, 16> Lookahead(16);
    size_t NumLookahead = 0;
    for (;;) {
      size_t NumTokens = getLexer().peekTokens(Lookahead);
      bool AtEnd = false;
      for (size_t I = 0; I != NumTokens; ++I) {
        if (Lookahead[I].is(AsmToken::EndOfStatement) ||
            Lookahead[I].is(AsmToken::Eof)) {
          NumLookahead = I;
          AtEnd = true;
          break;
        }
      }
      if (AtEnd) {
        break;
      }
      if (NumTokens < Lookahead.size()) {
        NumLookahead = NumTokens;
        break;
      }
      Lookahead.resize(Lookahead.size() * 2);
    }

    auto getToken = [&](size_t Index) -> const AsmToken * {
      if (Index == 0)
        return &Parser.getTok();
      if (Index - 1 >= NumLookahead)
        return nullptr;
      return &Lookahead[Index - 1];
    };

    // Split only at a comma outside parenthesized, bracketed, or braced
    // expressions. This keeps FP-like symbols in memory operands from
    // influencing the transfer format.
    size_t OperandCount = 1 + NumLookahead;
    size_t FirstComma = OperandCount;
    unsigned Nesting = 0;
    for (size_t I = 0; I != OperandCount; ++I) {
      const AsmToken *Token = getToken(I);
      if (!Token || Token->is(AsmToken::EndOfStatement) ||
          Token->is(AsmToken::Eof))
        break;
      switch (Token->getKind()) {
      case AsmToken::LParen:
      case AsmToken::LBrac:
      case AsmToken::LCurly:
        ++Nesting;
        break;
      case AsmToken::RParen:
      case AsmToken::RBrac:
      case AsmToken::RCurly:
        if (Nesting)
          --Nesting;
        break;
      case AsmToken::Comma:
        if (!Nesting) {
          FirstComma = I;
        }
        break;
      default:
        break;
      }
      if (FirstComma != OperandCount)
        break;
    }

    auto getMaskClass = [&](size_t Start, size_t End) -> unsigned {
      const AsmToken *Token = getToken(Start);
      if (Token && Token->is(AsmToken::Percent))
        Token = getToken(++Start);
      if (!Token || Start >= End || Token->isNot(AsmToken::Identifier))
        return 0;

      return getFPURegisterMaskClass(Token->getString());
    };

    if (FirstComma != OperandCount) {
      FPMaskClass = getMaskClass(0, FirstComma);
      if (!FPMaskClass)
        FPMaskClass = getMaskClass(FirstComma + 1, OperandCount);
    }
  }
  const bool IsLegacyJump =
      Name.equals_insensitive("jra") || Name.equals_insensitive("jbsr");
  const char LegacyAddSize = Name.equals_insensitive("add.l") ? 'l'
                           : Name.equals_insensitive("add.w") ? 'w'
                           : getLegacySizeSuffix(Name, "add");
  const char LegacySubSize = Name.equals_insensitive("sub.l") ? 'l'
                           : Name.equals_insensitive("sub.w") ? 'w'
                           : getLegacySizeSuffix(Name, "sub");
  const char LegacyCmpSize = Name.equals_insensitive("cmp.l") ? 'l'
                           : Name.equals_insensitive("cmp.w") ? 'w'
                           : Name.equals_insensitive("cmp.b") ? 'b'
                           : getLegacySizeSuffix(Name, "cmp");
  const bool IsImmediateSource = getLexer().is(AsmToken::Hash);
  bool IsSunIndirectOperand = false;
  AsmToken Lookahead[2];
  unsigned NumTokens = getLexer().peekTokens(Lookahead);
  if (getLexer().is(AsmToken::Percent)) {
    IsSunIndirectOperand = NumTokens >= 2 &&
                           Lookahead[0].is(AsmToken::Identifier) &&
                           (Lookahead[1].is(AsmToken::At) ||
                            isSunAddressAtIdentifier(Lookahead[0].getString()));
  } else if (getLexer().is(AsmToken::Identifier)) {
    StringRef BaseRegister = Parser.getTok().getString();
    IsSunIndirectOperand = isSunAddressAtIdentifier(BaseRegister) ||
                           (isSunAddressRegisterName(BaseRegister) &&
                            NumTokens >= 1 && Lookahead[0].is(AsmToken::At));
  }

  StringRef LegacyMnemonic;
  if (Name.equals_insensitive("jra"))
    LegacyMnemonic = "jmp";
  else if (Name.equals_insensitive("jbsr"))
    LegacyMnemonic = "jsr";
  else {
    LegacyMnemonic = getLegacyMnemonic(Name, LegacyMnemonicStorage);
    if (LegacyCmpSize && getLexer().is(AsmToken::Hash)) {
      LegacyMnemonicStorage = "cmpi.";
      LegacyMnemonicStorage.push_back(LegacyCmpSize);
      LegacyMnemonic = LegacyMnemonicStorage;
    }
  }
  ParseSunSyntax =
      !LegacyMnemonic.empty() || IsSunIndirectOperand || IsLegacyJump ||
      IsLegacySunFMovem || IsLegacyFPUnaryInPlace;
  if (!LegacyMnemonic.empty())
    OperandMnemonic = LegacyMnemonic;
  if (IsLegacySunFMovem && FPMaskClass)
    OperandMnemonic = FPMaskClass == 2 ? "fmovem.l" : "fmovem.x";
  // Assemblers use EORI when EOR's first operand is immediate. Apply this to
  // both canonical and fused Sun spellings, while leaving register-source EOR
  // forms on their existing instruction path.
  const bool IsSizedEORMnemonic =
      OperandMnemonic.size() == 5 &&
      OperandMnemonic.starts_with_insensitive("eor.") &&
      (toLower(OperandMnemonic.back()) == 'b' ||
       toLower(OperandMnemonic.back()) == 'w' ||
       toLower(OperandMnemonic.back()) == 'l');
  if (IsImmediateSource && IsSizedEORMnemonic) {
    const char Size = toLower(OperandMnemonic.back());
    LegacyMnemonicStorage = "eori.";
    LegacyMnemonicStorage.push_back(Size);
    OperandMnemonic = LegacyMnemonicStorage;
  }
  applyMnemonicAliases(OperandMnemonic, getAvailableFeatures(), 0);
  Operands.push_back(M68kOperand::createToken(OperandMnemonic, Start, Start));
  ParseLegacyFPUControl = Name.equals_insensitive("fmovel");

  bool First = true;
  while (Parser.getTok().isNot(AsmToken::EndOfStatement)) {
    if (!First) {
      eatComma();
    } else {
      First = false;
    }

    ParseStatus MatchResult = MatchOperandParserImpl(
        Operands, OperandMnemonic, /*ParseForAllFeatures=*/true);
    if (MatchResult.isSuccess())
      continue;

    // Add custom operand formats here...
    SMLoc Loc = getLexer().getLoc();
    Parser.eatToEndOfStatement();
    ParseLegacyFPUControl = false;
    ParseSunSyntax = false;
    return Error(Loc, "unexpected token parsing operands");
  }

  // The original NeXT assembler's one-register FSQRTX, FABSX and FNEGX forms encode
  // the register number into both the source and destination fields.
  if (IsLegacyFPUnaryInPlace && Operands.size() == 2) {
    const auto *Source = static_cast<const M68kOperand *>(Operands[1].get());
    if (Source->isFPDReg()) {
      M68kMemOp Destination(M68kMemOp::Kind::Reg);
      Destination.OuterReg = Source->getReg();
      Destination.InnerReg = M68k::NoRegister;
      Destination.OuterDisp = nullptr;
      Destination.InnerDisp = nullptr;
      Destination.Scale = 1;
      Destination.IndexLong = true;
      Destination.DispSize = 0;
      Destination.Expr = nullptr;
      Destination.RegMask = 0;
      Destination.AtLeast68020 = STI->hasFeature(M68k::FeatureISA20);
      Destination.SunSyntax = true;
      Operands.push_back(M68kOperand::createMemOp(
          Destination, Source->getStartLoc(), Source->getEndLoc()));
    }
  }

  if (Operands.size() == 3) {
    const auto *Destination = static_cast<M68kOperand *>(Operands[2].get());
    const bool IsAddressRegister =
        Destination->isReg() &&
        M68k::AR32RegClass.contains(Destination->getReg());
    StringRef ReplacementStem;
    if (IsAddressRegister) {
      if (LegacyAddSize && LegacyAddSize != 'b')
        ReplacementStem = "adda";
      else if (LegacySubSize && LegacySubSize != 'b')
        ReplacementStem = "suba";
      else if (LegacyCmpSize && LegacyCmpSize != 'b')
        ReplacementStem = "cmpa";
    }

    if (!ReplacementStem.empty()) {
      LegacyMnemonicStorage = ReplacementStem;
      LegacyMnemonicStorage.push_back('.');
      char LegacySize = LegacyAddSize;
      if (!LegacySize)
        LegacySize = LegacySubSize;
      if (!LegacySize)
        LegacySize = LegacyCmpSize;
      LegacyMnemonicStorage.push_back(LegacySize);
      OperandMnemonic = LegacyMnemonicStorage;
      applyMnemonicAliases(OperandMnemonic, getAvailableFeatures(), 0);
      Operands[0] = M68kOperand::createToken(OperandMnemonic, Start, Start);
    }
  }

  if (IsLegacyJump && Operands.size() == 2) {
    auto *Target = static_cast<M68kOperand *>(Operands[1].get());
    bool IsBranchTarget = Target->isUnqualifiedAddr();
    if (Name.equals_insensitive("jra"))
      OperandMnemonic = IsBranchTarget ? "bra" : "jmp";
    else
      OperandMnemonic = IsBranchTarget ? "bsr.w" : "jsr";
    Operands[0] = M68kOperand::createToken(OperandMnemonic, Start, Start);
  }

  // Eat EndOfStatement.
  Parser.Lex();
  ParseLegacyFPUControl = false;
  ParseSunSyntax = false;
  return false;
}

bool M68kAsmParser::invalidOperand(SMLoc Loc, OperandVector const &Operands,
                                   uint64_t const &ErrorInfo) {
  SMLoc ErrorLoc = Loc;
  char const *Diag = 0;

  if (ErrorInfo != ~0U) {
    if (ErrorInfo >= Operands.size()) {
      Diag = "too few operands for instruction.";
    } else {
      auto const &Op = (M68kOperand const &)*Operands[ErrorInfo];
      if (Op.getStartLoc() != SMLoc()) {
        ErrorLoc = Op.getStartLoc();
      }
    }
  }

  if (!Diag) {
    Diag = "invalid operand for instruction";
  }

  return Error(ErrorLoc, Diag);
}

bool M68kAsmParser::missingFeature(SMLoc Loc, uint64_t const &ErrorInfo) {
  return Error(Loc, "instruction requires a CPU feature not currently enabled");
}

bool M68kAsmParser::emit(MCInst &Inst, SMLoc Loc, MCStreamer &Out) const {
  Inst.setLoc(Loc);
  Out.emitInstruction(Inst, *STI);

  return false;
}

bool M68kAsmParser::matchAndEmitInstruction(SMLoc Loc, unsigned &Opcode,
                                            OperandVector &Operands,
                                            MCStreamer &Out,
                                            uint64_t &ErrorInfo,
                                            bool MatchingInlineAsm) {
  MCInst Inst;
  unsigned MatchResult =
      MatchInstructionImpl(Operands, Inst, ErrorInfo, MatchingInlineAsm);

  switch (MatchResult) {
  case Match_Success:
    if (hasFullARIDisplacement(Inst) && !STI->hasFeature(M68k::FeatureISA20))
      return missingFeature(Loc, ErrorInfo);

    if (Out.getAssemblerPtr() &&
        getContext().getObjectFileType() == MCContext::IsELF &&
        (Inst.getOpcode() == M68k::JMP32b || Inst.getOpcode() == M68k::CALLb) &&
        Operands.size() == 2 &&
        static_cast<const M68kOperand *>(Operands[1].get())->isUnqualifiedAddr() &&
        Inst.getNumOperands() == 1 && Inst.getOperand(0).isExpr()) {
      MCValue Target;
      if (Inst.getOperand(0).getExpr()->evaluateAsRelocatable(Target, nullptr) &&
          Target.getSpecifier() == M68k::S_None && Target.getAddSym() &&
          !Target.getSubSym() &&
          !Target.getAddSym()->getName().ends_with_insensitive(".l") &&
          !Target.getAddSym()->getName().ends_with_insensitive(".w"))
        Inst.setOpcode(Inst.getOpcode() == M68k::JMP32b ? M68k::JMPGNU16
                                                       : M68k::CALLGNU16);
    }

    // CACR and MSP require M68020. The shared MOVEC encoding is selected by
    // the base opcode, so enforce their later CPU requirement from the
    // control-register number after matching.
    if (Inst.getOpcode() == M68k::MOVECControl_Rn ||
        Inst.getOpcode() == M68k::MOVEC_Rn_Control) {
      for (unsigned I = 0; I != Inst.getNumOperands(); ++I) {
        const MCOperand &Op = Inst.getOperand(I);
        if (Op.isReg() &&
            (Op.getReg() == M68k::CACR || Op.getReg() == M68k::MSP) &&
            !STI->hasFeature(M68k::FeatureISA20))
          return missingFeature(Loc, ErrorInfo);
      }
    }
    return emit(Inst, Loc, Out);
  case Match_MissingFeature:
    return missingFeature(Loc, ErrorInfo);
  case Match_InvalidOperand:
    return invalidOperand(Loc, Operands, ErrorInfo);
  case Match_MnemonicFail:
    return Error(Loc, "invalid instruction");
  default:
    return true;
  }
}

void M68kOperand::print(raw_ostream &OS, const MCAsmInfo &MAI) const {
  switch (Kind) {
  case KindTy::Invalid:
    OS << "invalid";
    break;

  case KindTy::Token:
    OS << "token '" << Token << "'";
    break;

  case KindTy::Imm: {
    int64_t Value;
    Expr->evaluateAsAbsolute(Value);
    OS << "immediate " << Value;
    break;
  }

  case KindTy::MemOp:
    MemOp.print(OS);
    break;

  case KindTy::BitfieldMem:
    OS << "(%" << BitfieldMemOp.BaseReg << "){%" << BitfieldMemOp.OffsetReg
       << ":%" << BitfieldMemOp.WidthReg << '}';
    break;

  case KindTy::BitfieldMixedMem:
    OS << "(%" << BitfieldMixedMemOp.BaseReg << "){%"
       << BitfieldMixedMemOp.OffsetReg << ':'
       << (BitfieldMixedMemOp.EncodedWidth == 0
               ? 32
               : static_cast<unsigned>(BitfieldMixedMemOp.EncodedWidth))
       << '}';
    break;

  case KindTy::BitfieldMixedReg:
    OS << '%' << BitfieldMixedRegOp.Reg << "{%"
       << BitfieldMixedRegOp.OffsetReg << ':'
       << (BitfieldMixedRegOp.EncodedWidth == 0
               ? 32
               : static_cast<unsigned>(BitfieldMixedRegOp.EncodedWidth))
       << '}';
    break;

  case KindTy::BitfieldStaticMem:
    if (BitfieldStaticMemOp.DispExpr)
      MAI.printExpr(OS, *BitfieldStaticMemOp.DispExpr);
    else
      OS << BitfieldStaticMemOp.Disp;
    OS << "(%" << BitfieldStaticMemOp.BaseReg << "){"
       << static_cast<unsigned>(BitfieldStaticMemOp.Offset) << ':'
       << (BitfieldStaticMemOp.EncodedWidth == 0
               ? 32
               : static_cast<unsigned>(BitfieldStaticMemOp.EncodedWidth))
       << '}';
    break;

  case KindTy::BitfieldStaticIndirectMem:
    OS << "(%" << BitfieldStaticIndirectMemOp.BaseReg << "){"
       << static_cast<unsigned>(BitfieldStaticIndirectMemOp.Offset) << ':'
       << (BitfieldStaticIndirectMemOp.EncodedWidth == 0
               ? 32
               : static_cast<unsigned>(BitfieldStaticIndirectMemOp.EncodedWidth))
       << '}';
    break;

  case KindTy::BitfieldAbsMem:
    MAI.printExpr(OS, *BitfieldAbsMemOp.Addr);
    OS << "{" << static_cast<unsigned>(BitfieldAbsMemOp.Offset) << ':'
       << (BitfieldAbsMemOp.EncodedWidth == 0
               ? 32
               : static_cast<unsigned>(BitfieldAbsMemOp.EncodedWidth))
       << '}';
    break;

  case KindTy::BitfieldStaticReg:
    OS << '%' << BitfieldStaticRegOp.Reg << '{'
       << static_cast<unsigned>(BitfieldStaticRegOp.Offset) << ':'
       << (BitfieldStaticRegOp.EncodedWidth == 0
               ? 32
               : static_cast<unsigned>(BitfieldStaticRegOp.EncodedWidth))
       << '}';
    break;
  }
}
