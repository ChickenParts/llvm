//===-- VAXAsmParser.cpp - Parse VAX assembly to MCInst -------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
// Parses GNU VAX assembly (binutils syntax):
//   movl %r1, %r2 | addl3 %r1, %r2, %r3 | movl $42, %r0
//   subl2 $16, %sp | cmpl %r0, $10 | beql target | calls $2, func
//   mtpr $31, $18 | mfpr $18, %r0 | 4(%ap) style memory
// VAX register-deferred and indexed operands are parsed as packed address
// specifiers and emitted by the MC code emitter.
// `symbol@GOT32` and `symbol@PLT32` provide explicit round-trip spellings for
// VAX ELF PIC relocations; GNU as selects these relocations contextually with
// `-k` instead.
// Registers accept an optional `%` prefix (`r0` and `%r0` both parse).
//===----------------------------------------------------------------------===//

#include "MCTargetDesc/VAXBaseInfo.h"
#include "MCTargetDesc/VAXMCExpr.h"
#include "MCTargetDesc/VAXMCTargetDesc.h"
#include "TargetInfo/VAXTargetInfo.h"
#include "llvm/ADT/StringRef.h"
#include "llvm/ADT/StringSwitch.h"
#include "llvm/ADT/Twine.h"
#include "llvm/MC/MCAsmInfo.h"
#include "llvm/MC/MCContext.h"
#include "llvm/MC/MCExpr.h"
#include "llvm/MC/MCInst.h"
#include "llvm/MC/MCInstrInfo.h"
#include "llvm/MC/MCParser/AsmLexer.h"
#include "llvm/MC/MCParser/MCAsmParser.h"
#include "llvm/MC/MCParser/MCParsedAsmOperand.h"
#include "llvm/MC/MCParser/MCTargetAsmParser.h"
#include "llvm/MC/MCStreamer.h"
#include "llvm/MC/MCSubtargetInfo.h"
#include "llvm/MC/MCSymbol.h"
#include "llvm/MC/TargetRegistry.h"
#include "llvm/Support/Casting.h"
#include "llvm/Support/Compiler.h"
#include "llvm/Support/MathExtras.h"
#include "llvm/Support/SMLoc.h"
#include <memory>

using namespace llvm;

static MCRegister MatchRegisterName(StringRef Name);
static MCRegister MatchRegisterAltName(StringRef Name);

namespace {

struct VAXOperand;

class VAXAsmParser : public MCTargetAsmParser {
#define GET_ASSEMBLER_HEADER
#include "VAXGenAsmMatcher.inc"

  bool parseInstruction(ParseInstructionInfo &Info, StringRef Name,
                        SMLoc NameLoc, OperandVector &Operands) override;
  bool parseRegister(MCRegister &Reg, SMLoc &StartLoc, SMLoc &EndLoc) override;
  ParseStatus tryParseRegister(MCRegister &Reg, SMLoc &StartLoc,
                               SMLoc &EndLoc) override;
  bool matchAndEmitInstruction(SMLoc IdLoc, unsigned &Opcode,
                               OperandVector &Operands, MCStreamer &Out,
                               uint64_t &ErrorInfo,
                               bool MatchingInlineAsm) override;
  bool parseOperand(OperandVector &Operands, StringRef Mnemonic);

public:
  VAXAsmParser(const MCSubtargetInfo &STI, MCAsmParser &Parser,
               const MCInstrInfo &MII)
      : MCTargetAsmParser(STI, MII) {
    MCAsmParserExtension::Initialize(Parser);
    Parser.addAliasForDirective(".word", ".2byte");
    setAvailableFeatures(ComputeAvailableFeatures(STI.getFeatureBits()));
  }

private:
  std::unique_ptr<VAXOperand> parseVAXRegister(bool RestorePercent);
  std::unique_ptr<VAXOperand> parseVAXOperand(bool ParseIndex = true);
  std::unique_ptr<VAXOperand> parseVAXIndex(std::unique_ptr<VAXOperand> Operand,
                                            SMLoc Start);
};

// A parsed VAX operand: either a register or a generic expression
// (immediate `$N`, constant displacement `D(B)`, or symbol).
struct VAXOperand : public MCParsedAsmOperand {
  enum KindTy : unsigned { k_Token, k_Register, k_Expr } Kind;
  SMLoc StartLoc, EndLoc;
  MCContext *Context = nullptr;
  bool IsImmediateSyntax = false;
  struct TokOp {
    const char *Data = nullptr;
    unsigned Length = 0;
  };
  struct RegOp {
    MCRegister Reg;
    RegOp() : Reg() {}
  };
  struct ExprOp {
    const MCExpr *E = nullptr;
  };
  union VAXOpUnion {
    TokOp Tok;
    RegOp Reg;
    ExprOp Expr;
    VAXOpUnion() {}
    ~VAXOpUnion() {}
  } U;

  VAXOperand(KindTy K) : Kind(K) {
    // Initialize the active union member; the parser fills it in.
    if (K == k_Token)
      new (&U.Tok) TokOp();
    else if (K == k_Register)
      new (&U.Reg) RegOp();
    else
      new (&U.Expr) ExprOp();
  }

  SMLoc getStartLoc() const override { return StartLoc; }
  SMLoc getEndLoc() const override { return EndLoc; }
  bool isToken() const override { return Kind == k_Token; }
  bool isReg() const override { return Kind == k_Register; }
  bool isImm() const override { return isVAXImmediate(); }
  bool isMem() const override { return isVAXMem(); }
  void print(raw_ostream &O, const MCAsmInfo &MAI) const override;
  MCRegister getReg() const override {
    assert(isReg());
    return U.Reg.Reg;
  }
  StringRef getToken() const {
    assert(isToken());
    return StringRef(U.Tok.Data, U.Tok.Length);
  }
  bool isVAXOp() const {
    return Kind == k_Expr || (Kind == k_Register && getReg() != VAX::PSL);
  }
  bool isVAXImmediate() const { return Kind == k_Expr && IsImmediateSyntax; }
  bool isVAXMem() const {
    return (Kind == k_Register && getReg() != VAX::PSL) ||
           (Kind == k_Expr && !IsImmediateSyntax);
  }
  bool isVAXMemoryOnly() const { return Kind == k_Expr && !IsImmediateSyntax; }
  bool isVAXAddr() const { return isVAXOp(); }
  bool isBrTarget() const {
    if (Kind != k_Expr || IsImmediateSyntax)
      return false;
    VAXMCExpr::Kind ExprKind;
    unsigned RegNo;
    return !VAXMCExpr::getKind(getExpr(), ExprKind, RegNo);
  }
  bool isCallTarget() const { return isVAXOp(); }
  const MCExpr *getExpr() const {
    assert(Kind == k_Expr);
    return U.Expr.E;
  }
  void addImmOperands(MCInst &Inst, unsigned N) const {
    assert(N == 1 && isImm());
    if (const auto *CE = dyn_cast<MCConstantExpr>(getExpr()))
      Inst.addOperand(MCOperand::createImm(CE->getValue()));
    else
      Inst.addOperand(MCOperand::createExpr(VAXMCExpr::createExpr(
          getExpr(), VAXMCExpr::Kind::Immediate, 0, *Context)));
  }
  void addRegOperands(MCInst &Inst, unsigned N) const {
    assert(N == 1 && isReg());
    Inst.addOperand(MCOperand::createReg(getReg()));
  }
  void addVAXOpOperands(MCInst &Inst, unsigned N) const {
    assert(N == 1 && isVAXOp());
    if (isReg())
      Inst.addOperand(MCOperand::createReg(getReg()));
    else if (IsImmediateSyntax)
      addImmOperands(Inst, N);
    else
      Inst.addOperand(MCOperand::createExpr(getExpr()));
  }
  void addVAXAddrOperands(MCInst &Inst, unsigned N) const {
    addVAXOpOperands(Inst, N);
  }
  void addVAXMemOperands(MCInst &Inst, unsigned N) const {
    assert(N == 1 && isVAXMem());
    if (isReg()) {
      Inst.addOperand(MCOperand::createReg(getReg()));
      return;
    }
    int64_t Value;
    const MCExpr *E = getExpr();
    if (E->evaluateAsAbsolute(Value))
      E = VAXMCExpr::createExpr(E, VAXMCExpr::Kind::Absolute, 0, *Context);
    Inst.addOperand(MCOperand::createExpr(E));
  }
  void addBrTargetOperands(MCInst &Inst, unsigned N) const {
    addVAXOpOperands(Inst, N);
  }
  void addVAXReadOperands(MCInst &Inst, unsigned N) const {
    assert(N == 1 && isVAXOp());
    if (IsImmediateSyntax)
      addImmOperands(Inst, N);
    else
      addVAXMemOperands(Inst, N);
  }
  void addCCOpOperands(MCInst &Inst, unsigned N) const {
    llvm_unreachable("condition codes are mnemonic-fixed");
  }
  static std::unique_ptr<VAXOperand> createToken(StringRef Str, SMLoc Loc) {
    auto Op = std::make_unique<VAXOperand>(k_Token);
    Op->U.Tok.Data = Str.data();
    Op->U.Tok.Length = Str.size();
    Op->StartLoc = Op->EndLoc = Loc;
    return Op;
  }
  static std::unique_ptr<VAXOperand> createReg(MCRegister R, SMLoc S, SMLoc E) {
    auto Op = std::make_unique<VAXOperand>(k_Register);
    Op->U.Reg.Reg = R;
    Op->StartLoc = S;
    Op->EndLoc = E;
    return Op;
  }
  static std::unique_ptr<VAXOperand> createExpr(const MCExpr *E, SMLoc S,
                                                SMLoc E2, MCContext &Ctx,
                                                bool Immediate = false) {
    auto Op = std::make_unique<VAXOperand>(k_Expr);
    Op->U.Expr.E = E;
    Op->StartLoc = S;
    Op->EndLoc = E2;
    Op->Context = &Ctx;
    Op->IsImmediateSyntax = Immediate;
    return Op;
  }
};

} // namespace

static const MCExpr *makeDeferredVAXExpr(const MCExpr *Expr, MCContext &Ctx,
                                         StringRef &ErrorMessage) {
  VAXMCExpr::Kind Kind;
  unsigned RegNo;
  const MCSpecifierExpr *Specifier = nullptr;
  if (!VAXMCExpr::getKind(Expr, Kind, RegNo, &Specifier)) {
    int64_t Value;
    if (Expr->evaluateAsAbsolute(Value))
      return VAXMCExpr::createExpr(Expr, VAXMCExpr::Kind::Absolute, 0, Ctx);
    return VAXMCExpr::createExpr(Expr, VAXMCExpr::Kind::Deferred, 0, Ctx);
  }
  if (!Specifier) {
    ErrorMessage = "deferred dynamic relocation operands are not supported";
    return nullptr;
  }

  const MCExpr *Value = Specifier->getSubExpr();
  switch (Kind) {
  case VAXMCExpr::Kind::Absolute:
    return VAXMCExpr::createExpr(Value, VAXMCExpr::Kind::Absolute, 0, Ctx);
  case VAXMCExpr::Kind::Index: {
    const MCExpr *Base = makeDeferredVAXExpr(Value, Ctx, ErrorMessage);
    if (!Base)
      return nullptr;
    return VAXMCExpr::createExpr(Base, VAXMCExpr::Kind::Index, RegNo, Ctx);
  }
  case VAXMCExpr::Kind::RegisterIndirect:
    // GNU as represents *(Rn) as byte-displacement-deferred with zero offset.
    return VAXMCExpr::createRegisterExpr(
        0, RegNo, VAXMCExpr::Kind::RegisterDisplacementDeferred, Ctx);
  case VAXMCExpr::Kind::RegisterAutoIncrement:
    if (RegNo == 15) {
      ErrorMessage = "program counter auto-increment needs an explicit payload";
      return nullptr;
    }
    return VAXMCExpr::createRegisterExpr(
        0, RegNo, VAXMCExpr::Kind::RegisterAutoIncrementDeferred, Ctx);
  case VAXMCExpr::Kind::RegisterDisplacement: {
    int64_t Displacement;
    if (!Value->evaluateAsAbsolute(Displacement)) {
      ErrorMessage = "deferred displacement must be an absolute constant";
      return nullptr;
    }
    return VAXMCExpr::createRegisterExpr(
        Displacement, RegNo, VAXMCExpr::Kind::RegisterDisplacementDeferred,
        Ctx);
  }
  case VAXMCExpr::Kind::RegisterAutoDecrement:
    ErrorMessage = "auto-decrement cannot be deferred";
    return nullptr;
  default:
    ErrorMessage = "unsupported deferred operand form";
    return nullptr;
  }
}

void VAXOperand::print(raw_ostream &O, const MCAsmInfo &MAI) const {
  switch (Kind) {
  case k_Token:
    O << "Token: \"" << getToken() << "\"";
    break;
  case k_Register:
    O << "Register: " << getReg().id();
    break;
  case k_Expr:
    O << "Expr: \"";
    MAI.printExpr(O, *getExpr());
    O << "\"";
    break;
  }
}

std::unique_ptr<VAXOperand>
VAXAsmParser::parseVAXRegister(bool RestorePercent) {
  AsmLexer &Lexer = getParser().getLexer();
  SMLoc Start = getParser().getTok().getLoc();
  std::optional<AsmToken> PercentTok;
  if (Lexer.getKind() == AsmToken::Percent) {
    PercentTok = getParser().getTok();
    getParser().Lex();
  }
  if (Lexer.getKind() == AsmToken::Identifier) {
    StringRef Name = Lexer.getTok().getIdentifier();
    MCRegister Reg = MatchRegisterName(Name);
    if (!Reg)
      Reg = MatchRegisterAltName(Name);
    if (Reg) {
      SMLoc End = Lexer.getTok().getEndLoc();
      getParser().Lex();
      return VAXOperand::createReg(Reg, Start, End);
    }
  }
  if (PercentTok && RestorePercent)
    Lexer.UnLex(*PercentTok);
  return nullptr;
}

std::unique_ptr<VAXOperand>
VAXAsmParser::parseVAXIndex(std::unique_ptr<VAXOperand> Operand, SMLoc Start) {
  AsmLexer &Lexer = getParser().getLexer();
  if (Lexer.getKind() != AsmToken::LBrac)
    return Operand;
  // A bare register is an operand in its own right, not an indexed memory
  // base (GNU rejects `%r1[%r2]`).  Parenthesized and displacement forms are
  // represented as expressions and may carry an index prefix.
  if (!Operand->isVAXMem() || Operand->isReg()) {
    Error(getParser().getTok().getLoc(),
          Operand->isVAXImmediate() ? "immediate operand cannot be indexed"
                                    : "indexed operand requires a memory base");
    return nullptr;
  }

  getParser().Lex();
  auto Index = parseVAXRegister(/*RestorePercent=*/false);
  if (!Index) {
    Error(getParser().getTok().getLoc(), "expected index register");
    return nullptr;
  }
  if (Index->getReg() == VAX::PSL) {
    Error(Index->getStartLoc(), "condition code register cannot be an index");
    return nullptr;
  }
  unsigned IndexReg = getVAXRegisterNumbering(Index->getReg());
  if (IndexReg == 15) {
    Error(Index->getStartLoc(), "program counter cannot be an index register");
    return nullptr;
  }
  if (Lexer.getKind() != AsmToken::RBrac) {
    Error(getParser().getTok().getLoc(), "expected ']' after index register");
    return nullptr;
  }
  getParser().Lex();
  if (Lexer.getKind() == AsmToken::LBrac) {
    Error(getParser().getTok().getLoc(),
          "multiple index registers are not supported");
    return nullptr;
  }

  MCContext &Ctx = getParser().getContext();
  const MCExpr *BaseExpr = Operand->getExpr();
  int64_t AbsoluteValue;
  VAXMCExpr::Kind BaseKind;
  unsigned BaseReg;
  if (!VAXMCExpr::getKind(BaseExpr, BaseKind, BaseReg) &&
      BaseExpr->evaluateAsAbsolute(AbsoluteValue))
    BaseExpr = VAXMCExpr::createExpr(BaseExpr, VAXMCExpr::Kind::Absolute, 0,
                                    Ctx);
  const MCExpr *Expr = VAXMCExpr::createExpr(
      BaseExpr, VAXMCExpr::Kind::Index, IndexReg, Ctx);
  return VAXOperand::createExpr(Expr, Start, getParser().getTok().getLoc(),
                                Ctx);
}

// Parse a register, immediate, signed constant displacement(base), or symbol.
std::unique_ptr<VAXOperand> VAXAsmParser::parseVAXOperand(bool ParseIndex) {
  AsmLexer &Lexer = getParser().getLexer();
  SMLoc Start = getParser().getTok().getLoc();
  auto MaybeParseIndex = [&](std::unique_ptr<VAXOperand> Operand) {
    if (ParseIndex)
      return parseVAXIndex(std::move(Operand), Start);
    return Operand;
  };
  if (Lexer.getKind() == AsmToken::Star) {
    getParser().Lex();
    if (Lexer.getKind() == AsmToken::Star) {
      Error(Start, "nested deferred operands are not supported");
      return nullptr;
    }

    auto Operand = parseVAXOperand(/*ParseIndex=*/false);
    if (!Operand)
      return nullptr;
    MCContext &Ctx = getParser().getContext();
    const MCExpr *Expr = nullptr;
    if (Operand->isReg()) {
      if (Operand->getReg() == VAX::PSL) {
        Error(Start, "condition code register has no operand specifier");
        return nullptr;
      }
      Expr = VAXMCExpr::createRegisterExpr(
          0, getVAXRegisterNumbering(Operand->getReg()),
          VAXMCExpr::Kind::RegisterIndirect, Ctx);
    } else if (Operand->isVAXImmediate()) {
      Expr = VAXMCExpr::createExpr(Operand->getExpr(),
                                   VAXMCExpr::Kind::Absolute, 0, Ctx);
    } else {
      StringRef ErrorMessage;
      Expr = makeDeferredVAXExpr(Operand->getExpr(), Ctx, ErrorMessage);
      if (!Expr) {
        if (ErrorMessage.empty())
          ErrorMessage = "unsupported deferred operand form";
        Error(Start, ErrorMessage);
        return nullptr;
      }
    }
    return MaybeParseIndex(VAXOperand::createExpr(
        Expr, Start, getParser().getTok().getLoc(), Ctx));
  }

  // Recognize the auto-decrement form before generic unary-minus expression
  // parsing. A minus not followed by '(' remains part of the expression.
  if (Lexer.getKind() == AsmToken::Minus) {
    AsmToken Minus = getParser().getTok();
    getParser().Lex();
    if (Lexer.getKind() == AsmToken::LParen) {
      AsmToken LParen = getParser().getTok();
      getParser().Lex();
      auto Base = parseVAXRegister(/*RestorePercent=*/true);
      if (!Base) {
        // `-(constant)` is also a valid unary-minus expression. Restore the
        // two tokens so the ordinary expression parser can handle it.
        Lexer.UnLex(LParen);
        Lexer.UnLex(Minus);
      } else if (Base->getReg() == VAX::PSL) {
        Error(getParser().getTok().getLoc(),
              "expected base register in auto-decrement operand");
        return nullptr;
      } else {
        if (Lexer.getKind() != AsmToken::RParen) {
          Error(getParser().getTok().getLoc(),
                "expected ')' after base register");
          return nullptr;
        }
        getParser().Lex();
        unsigned RegNo = getVAXRegisterNumbering(Base->getReg());
        if (RegNo == 15) {
          Error(Start, "program counter cannot use auto-decrement");
          return nullptr;
        }
        MCContext &Ctx = getParser().getContext();
        const MCExpr *Expr = VAXMCExpr::createRegisterExpr(
            0, RegNo, VAXMCExpr::Kind::RegisterAutoDecrement, Ctx);
        return MaybeParseIndex(VAXOperand::createExpr(
            Expr, Start, getParser().getTok().getLoc(), Ctx));
      }
    } else {
      Lexer.UnLex(Minus);
    }
  }

  if (Lexer.getKind() == AsmToken::Percent ||
      Lexer.getKind() == AsmToken::Identifier) {
    if (auto R = parseVAXRegister(/*RestorePercent=*/true))
      return MaybeParseIndex(std::move(R));
  }
  if (Lexer.getKind() == AsmToken::Dollar) {
    getParser().Lex();
    const MCExpr *E = nullptr;
    if (getParser().parseExpression(E))
      return nullptr;
    MCContext &Ctx = getParser().getContext();
    return MaybeParseIndex(VAXOperand::createExpr(
        E, Start, getParser().getTok().getLoc(), Ctx, true));
  }

  if (Lexer.getKind() == AsmToken::LParen) {
    getParser().Lex();
    auto Base = parseVAXRegister(/*RestorePercent=*/false);
    if (!Base || Base->getReg() == VAX::PSL) {
      Error(getParser().getTok().getLoc(),
            "expected base register in register-indirect operand");
      return nullptr;
    }
    if (Lexer.getKind() != AsmToken::RParen) {
      Error(getParser().getTok().getLoc(), "expected ')' after base register");
      return nullptr;
    }
    getParser().Lex();
    bool AutoIncrement = false;
    if (Lexer.getKind() == AsmToken::Plus) {
      AutoIncrement = true;
      getParser().Lex();
    }
    unsigned RegNo = getVAXRegisterNumbering(Base->getReg());
    if (AutoIncrement && RegNo == 15) {
      // PC autoincrement is the immediate operand mode.  With no explicit
      // expression, GNU syntax denotes the zero literal; representing that
      // as an immediate also prevents it from matching a memory destination.
      MCContext &Ctx = getParser().getContext();
      return MaybeParseIndex(VAXOperand::createExpr(
          MCConstantExpr::create(0, Ctx), Start, getParser().getTok().getLoc(),
          Ctx, /*Immediate=*/true));
    }
    MCContext &Ctx = getParser().getContext();
    const MCExpr *Reg = VAXMCExpr::createRegisterExpr(
        0, RegNo,
        AutoIncrement ? VAXMCExpr::Kind::RegisterAutoIncrement
                      : VAXMCExpr::Kind::RegisterIndirect,
        Ctx);
    return MaybeParseIndex(VAXOperand::createExpr(
        Reg, Start, getParser().getTok().getLoc(), Ctx));
  }

  const MCExpr *E = nullptr;
  if (getParser().parseExpression(E))
    return nullptr;
  // Generic expression parsing stops before the VAX base-register suffix.
  // Fold the signed displacement before wrapping it in the representation
  // shared with the emitter; a unary-minus expression is not a relocation.
  if (Lexer.getKind() == AsmToken::LParen) {
    int64_t Disp;
    if (!E->evaluateAsAbsolute(Disp) || !isInt<32>(Disp)) {
      Error(Start, "displacement must be a signed 32-bit constant");
      return nullptr;
    }
    getParser().Lex();
    auto Base = parseVAXRegister(/*RestorePercent=*/false);
    if (!Base || Base->getReg() == VAX::PSL) {
      Error(getParser().getTok().getLoc(),
            "expected base register in displacement operand");
      return nullptr;
    }
    if (Lexer.getKind() != AsmToken::RParen) {
      Error(getParser().getTok().getLoc(), "expected ')' after base register");
      return nullptr;
    }
    getParser().Lex();
    MCContext &Ctx = getParser().getContext();
    E = VAXMCExpr::createRegisterExpr(
        Disp, getVAXRegisterNumbering(Base->getReg()),
        VAXMCExpr::Kind::RegisterDisplacement, Ctx);
  }
  MCContext &Ctx = getParser().getContext();
  return MaybeParseIndex(
      VAXOperand::createExpr(E, Start, getParser().getTok().getLoc(), Ctx));
}

bool VAXAsmParser::parseOperand(OperandVector &Operands,
                                StringRef /*Mnemonic*/) {
  if (auto Op = parseVAXOperand()) {
    Operands.push_back(std::move(Op));
    return false;
  }
  return true;
}

bool VAXAsmParser::parseRegister(MCRegister &Reg, SMLoc &StartLoc,
                                 SMLoc &EndLoc) {
  const AsmToken &Tok = getParser().getTok();
  StartLoc = Tok.getLoc();
  EndLoc = Tok.getEndLoc();
  if (auto Op = parseVAXRegister(/*RestorePercent=*/false)) {
    Reg = Op->getReg();
    return false;
  }
  return true;
}

ParseStatus VAXAsmParser::tryParseRegister(MCRegister &Reg, SMLoc &StartLoc,
                                           SMLoc &EndLoc) {
  const AsmToken &Tok = getParser().getTok();
  StartLoc = Tok.getLoc();
  EndLoc = Tok.getEndLoc();
  if (auto Op = parseVAXRegister(/*RestorePercent=*/true)) {
    Reg = Op->getReg();
    return ParseStatus::Success;
  }
  return ParseStatus::NoMatch;
}

bool VAXAsmParser::parseInstruction(ParseInstructionInfo &Info, StringRef Name,
                                    SMLoc NameLoc, OperandVector &Operands) {
  // VAX branch mnemonics carry the condition in the opcode
  // (beql/bneq/bgtr/.../blssu/bgequ/bcc/bcs/bvc/bvs/brb/brw); the matcher
  // sees the full mnemonic, so keep Name as-is.
  Operands.push_back(VAXOperand::createToken(Name, NameLoc));
  // Comma-separated VAX operands.
  while (!getParser().getTok().is(AsmToken::EndOfStatement)) {
    if (!getParser().getTok().is(AsmToken::Comma)) {
      // First operand directly follows mnemonic.
      if (Operands.size() > 1)
        break;
    } else {
      getParser().Lex(); // eat comma
    }
    bool Failed = parseOperand(Operands, Name);
    if (!Failed)
      continue;
    // Operand parse failed; report failure so the diagnostic points at
    // the bad operand rather than silently truncating the instruction.
    return true;
  }
  if (getParser().parseEOL())
    return true;
  return false;
}

bool VAXAsmParser::matchAndEmitInstruction(SMLoc IdLoc, unsigned &Opcode,
                                           OperandVector &Operands,
                                           MCStreamer &Out, uint64_t &ErrorInfo,
                                           bool MatchingInlineAsm) {
  MCInst Inst;
  unsigned MatchResult =
      MatchInstructionImpl(Operands, Inst, ErrorInfo, MatchingInlineAsm);
  switch (MatchResult) {
  case Match_Success:
    Inst.setLoc(IdLoc);
    Out.emitInstruction(Inst, getSTI());
    return false;
  case Match_MissingFeature:
    return Error(IdLoc, "instruction use requires an option to be enabled");
  case Match_MnemonicFail:
    return Error(IdLoc, "unrecognized instruction mnemonic");
  case Match_InvalidOperand:
    return Error(IdLoc, "invalid operand for instruction");
  case Match_InvalidTiedOperand:
    return Error(IdLoc, "invalid tied operand");
  default:
    return Error(IdLoc, "unknown match failure");
  }
}

extern "C" LLVM_ABI LLVM_EXTERNAL_VISIBILITY void LLVMInitializeVAXAsmParser() {
  RegisterMCAsmParser<VAXAsmParser> X(getTheVAXTarget());
}

#define GET_REGISTER_MATCHER
#define GET_MATCHER_IMPLEMENTATION
#include "VAXGenAsmMatcher.inc"
