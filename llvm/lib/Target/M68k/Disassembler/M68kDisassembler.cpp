//===-- M68kDisassembler.cpp - Disassembler for M68k ------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// This file is part of the M68k Disassembler.
//
//===----------------------------------------------------------------------===//

#include "M68k.h"
#include "M68kRegisterInfo.h"
#include "M68kSubtarget.h"
#include "MCTargetDesc/M68kMCCodeEmitter.h"
#include "MCTargetDesc/M68kMCTargetDesc.h"
#include "TargetInfo/M68kTargetInfo.h"

#include "llvm/MC/MCAsmInfo.h"
#include "llvm/MC/MCContext.h"
#include "llvm/MC/MCDecoder.h"
#include "llvm/MC/MCDecoderOps.h"
#include "llvm/MC/MCDisassembler/MCDisassembler.h"
#include "llvm/MC/MCInst.h"
#include "llvm/MC/TargetRegistry.h"
#include "llvm/Support/Endian.h"
#include "llvm/Support/ErrorHandling.h"
#include "llvm/Support/MathExtras.h"

using namespace llvm;
using namespace llvm::MCD;

#define DEBUG_TYPE "m68k-disassembler"

typedef MCDisassembler::DecodeStatus DecodeStatus;

static const unsigned RegisterDecode[] = {
    M68k::D0,    M68k::D1,  M68k::D2,  M68k::D3,  M68k::D4,  M68k::D5,
    M68k::D6,    M68k::D7,  M68k::A0,  M68k::A1,  M68k::A2,  M68k::A3,
    M68k::A4,    M68k::A5,  M68k::A6,  M68k::SP,  M68k::FP0, M68k::FP1,
    M68k::FP2,   M68k::FP3, M68k::FP4, M68k::FP5, M68k::FP6, M68k::FP7,
    M68k::FPIAR, M68k::FPS, M68k::FPC};

static DecodeStatus DecodeRegisterClass(MCInst &Inst, uint64_t RegNo,
                                        uint64_t Address, const void *Decoder) {
  if (RegNo >= 24)
    return DecodeStatus::Fail;
  Inst.addOperand(MCOperand::createReg(RegisterDecode[RegNo]));
  return DecodeStatus::Success;
}

static DecodeStatus DecodeDR32RegisterClass(MCInst &Inst, uint64_t RegNo,
                                            uint64_t Address,
                                            const void *Decoder) {
  return DecodeRegisterClass(Inst, RegNo, Address, Decoder);
}

static DecodeStatus DecodeDR16RegisterClass(MCInst &Inst, uint64_t RegNo,
                                            uint64_t Address,
                                            const void *Decoder) {
  return DecodeRegisterClass(Inst, RegNo, Address, Decoder);
}

static DecodeStatus DecodeDR8RegisterClass(MCInst &Inst, uint64_t RegNo,
                                           uint64_t Address,
                                           const void *Decoder) {
  return DecodeRegisterClass(Inst, RegNo, Address, Decoder);
}

static DecodeStatus DecodeAR32RegisterClass(MCInst &Inst, uint64_t RegNo,
                                            uint64_t Address,
                                            const void *Decoder) {
  return DecodeRegisterClass(Inst, RegNo | 8ULL, Address, Decoder);
}

static DecodeStatus DecodeAR16RegisterClass(MCInst &Inst, uint64_t RegNo,
                                            uint64_t Address,
                                            const void *Decoder) {
  return DecodeRegisterClass(Inst, RegNo | 8ULL, Address, Decoder);
}

static DecodeStatus DecodeXR32RegisterClass(MCInst &Inst, uint64_t RegNo,
                                            uint64_t Address,
                                            const void *Decoder) {
  return DecodeRegisterClass(Inst, RegNo, Address, Decoder);
}

static DecodeStatus DecodeXR16RegisterClass(MCInst &Inst, uint64_t RegNo,
                                            uint64_t Address,
                                            const void *Decoder) {
  return DecodeRegisterClass(Inst, RegNo, Address, Decoder);
}

static DecodeStatus DecodeFPDRRegisterClass(MCInst &Inst, uint64_t RegNo,
                                            uint64_t Address,
                                            const void *Decoder) {
  return DecodeRegisterClass(Inst, RegNo | 16ULL, Address, Decoder);
}
#define DecodeFPDR32RegisterClass DecodeFPDRRegisterClass
#define DecodeFPDR64RegisterClass DecodeFPDRRegisterClass
#define DecodeFPDR80RegisterClass DecodeFPDRRegisterClass

static DecodeStatus DecodeFPCSCRegisterClass(MCInst &Inst, uint64_t RegNo,
                                             uint64_t Address,
                                             const void *Decoder) {
  return DecodeRegisterClass(Inst, (RegNo >> 1) + 24, Address, Decoder);
}
#define DecodeFPICRegisterClass DecodeFPCSCRegisterClass

static DecodeStatus DecodeCCRCRegisterClass(MCInst &Inst,
                                            const MCDisassembler *Decoder) {
  Inst.addOperand(MCOperand::createReg(M68k::CCR));
  return DecodeStatus::Success;
}

static DecodeStatus DecodeSRCRegisterClass(MCInst &Inst,
                                           const MCDisassembler *Decoder) {
  Inst.addOperand(MCOperand::createReg(M68k::SR));
  return DecodeStatus::Success;
}

static DecodeStatus DecodeMOVECRegCRegisterClass(MCInst &Inst,
                                                 uint64_t RegNo,
                                                 uint64_t Address,
                                                 const void *Decoder) {
  unsigned Reg;
  switch (RegNo) {
  case 0:
    Reg = M68k::SFC;
    break;
  case 1:
    Reg = M68k::DFC;
    break;
  case 2:
    if (!static_cast<const MCDisassembler *>(Decoder)
             ->getSubtargetInfo()
             .hasFeature(M68k::FeatureISA20))
      return DecodeStatus::Fail;
    Reg = M68k::CACR;
    break;
  case 0x801:
    Reg = M68k::VBR;
    break;
  default:
    return DecodeStatus::Fail;
  }
  Inst.addOperand(MCOperand::createReg(Reg));
  return DecodeStatus::Success;
}

static DecodeStatus DecodeUSPCRegisterClass(MCInst &Inst,
                                            const MCDisassembler *Decoder) {
  Inst.addOperand(MCOperand::createReg(M68k::USP));
  return DecodeStatus::Success;
}

static DecodeStatus DecodeImm32(MCInst &Inst, uint64_t Imm, uint64_t Address,
                                const void *Decoder) {
  Inst.addOperand(MCOperand::createImm(M68k::swapWord<uint32_t>(Imm)));
  return DecodeStatus::Success;
}

static DecodeStatus DecodePairDrRegisterClass(MCInst &Inst, uint64_t RegNo,
                                              uint64_t Address,
                                              const void *Decoder) {
  if (Inst.getNumOperands() < 2 || !Inst.getOperand(1).isReg())
    return DecodeStatus::Fail;
  Inst.addOperand(MCOperand::createReg(Inst.getOperand(1).getReg()));
  return DecodeStatus::Success;
}

static DecodeStatus DecodeInverseMoveMask(MCInst &Inst, uint64_t Mask,
                                          int64_t Address,
                                          const MCDisassembler *Decoder) {
  assert(isUInt<16>(Mask));
  Inst.addOperand(MCOperand::createImm(
      reverseBits<uint16_t>(static_cast<uint16_t>(Mask))));
  return DecodeStatus::Success;
}

static DecodeStatus DecodeInverseFPMoveMask(MCInst &Inst, uint64_t Mask,
                                            int64_t Address,
                                            const MCDisassembler *Decoder) {
  assert(isUInt<8>(Mask));
  Inst.addOperand(
      MCOperand::createImm(reverseBits<uint8_t>(static_cast<uint8_t>(Mask))));
  return DecodeStatus::Success;
}

static DecodeStatus DecodeAbsAddr16(MCInst &Inst, uint64_t Imm,
                                    uint64_t Address, const void *Decoder) {
  Inst.addOperand(MCOperand::createImm(static_cast<uint16_t>(Imm)));
  return DecodeStatus::Success;
}

static DecodeStatus DecodePCRelDisp8(MCInst &Inst, uint64_t Imm,
                                     uint64_t Address, const void *Decoder) {
  Inst.addOperand(MCOperand::createImm(static_cast<int8_t>(Imm)));
  return DecodeStatus::Success;
}

static DecodeStatus DecodePCRelDisp16(MCInst &Inst, uint64_t Imm,
                                      uint64_t Address, const void *Decoder) {
  Inst.addOperand(MCOperand::createImm(static_cast<int16_t>(Imm)));
  return DecodeStatus::Success;
}

static DecodeStatus DecodeScale(MCInst &Inst, uint64_t Imm, uint64_t Address,
                                const void *Decoder) {
  assert(isUInt<2>(Imm));
  Inst.addOperand(MCOperand::createImm(1 << Imm));
  return DecodeStatus::Success;
}

static DecodeStatus DecodeShiftCount(MCInst &Inst, uint64_t Count,
                                     uint64_t Address, const void *Decoder) {
  assert(isUInt<3>(Count));
  if (Count == 0)
    Count = 8;
  Inst.addOperand(MCOperand::createImm(Count));
  return DecodeStatus::Success;
}

static DecodeStatus DecodeIndexRegister(MCInst &Inst, uint64_t IndexReg,
                                        uint64_t Address, const void *Decoder) {
  // 4 bits actual RegNo + 1 bit index suppress
  assert(isUInt<5>(IndexReg));
  if (IndexReg & 0b10000) {
    // Index suppress, fill in with NoReg
    Inst.addOperand(MCOperand::createReg(M68k::NoRegister));
    return DecodeStatus::Success;
  }

  return DecodeXR32RegisterClass(Inst, IndexReg & 0b1111, Address, Decoder);
}

#include "M68kGenDisassemblerTables.inc"

#undef DecodeFPDR32RegisterClass
#undef DecodeFPDR64RegisterClass
#undef DecodeFPDR80RegisterClass
#undef DecodeFPICRegisterClass

/// A disassembler class for M68k.
struct M68kDisassembler : public MCDisassembler {
  M68kDisassembler(const MCSubtargetInfo &STI, MCContext &Ctx)
      : MCDisassembler(STI, Ctx) {}
  virtual ~M68kDisassembler() {}

  DecodeStatus getInstruction(MCInst &Instr, uint64_t &Size,
                              ArrayRef<uint8_t> Bytes, uint64_t Address,
                              raw_ostream &CStream) const override;
};

DecodeStatus M68kDisassembler::getInstruction(MCInst &Instr, uint64_t &Size,
                                              ArrayRef<uint8_t> Bytes,
                                              uint64_t Address,
                                              raw_ostream &CStream) const {
  if (Bytes.size() < 2) {
    Size = 0;
    return DecodeStatus::Fail;
  }

  DecodeStatus Result;
  auto MakeUp = [&](APInt &Insn, unsigned InstrBits) {
    unsigned Idx = Insn.getBitWidth() >> 3;
    unsigned RoundUp = alignTo(InstrBits, Align(16));
    if (RoundUp > Insn.getBitWidth())
      Insn = Insn.zext(RoundUp);
    RoundUp = RoundUp >> 3;
    // Missing extension words are zero-padded for table traversal. The
    // selected opcode's length is checked against Bytes after decoding.
    for (; Idx < RoundUp; Idx += 2) {
      if (Idx + 1 >= Bytes.size())
        break;
      Insn.insertBits(support::endian::read16be(&Bytes[Idx]), Idx * 8, 16);
    }
  };
  APInt Insn(16, support::endian::read16be(Bytes.data()));
  // 2 bytes of data are consumed, so set Size to 2
  // If we don't do this, disassembler may generate result even
  // the encoding is invalid. We need to let it fail correctly.
  Size = 2;
  Result = decodeInstruction(DecoderTable80, Instr, Insn, Address, this, STI,
                             MakeUp);
  if (Result != DecodeStatus::Fail &&
      (InstrLenTable[Instr.getOpcode()] >> 3) > Bytes.size())
    Result = DecodeStatus::Fail;
  if (Result == DecodeStatus::Success)
    Size = InstrLenTable[Instr.getOpcode()] >> 3;
  return Result;
}

static MCDisassembler *createM68kDisassembler(const Target &T,
                                              const MCSubtargetInfo &STI,
                                              MCContext &Ctx) {
  return new M68kDisassembler(STI, Ctx);
}

extern "C" LLVM_EXTERNAL_VISIBILITY void LLVMInitializeM68kDisassembler() {
  // Register the disassembler.
  TargetRegistry::RegisterMCDisassembler(getTheM68kTarget(),
                                         createM68kDisassembler);
}
