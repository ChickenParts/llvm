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

#include "llvm/ADT/STLExtras.h"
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
  constexpr unsigned RegisterCount =
      sizeof(RegisterDecode) / sizeof(RegisterDecode[0]);
  if (RegNo >= RegisterCount)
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
  // FPIAR, FPSR, and FPCR occupy selector values 0b001, 0b010, and 0b100.
  if (RegNo != 0b001 && RegNo != 0b010 && RegNo != 0b100)
    return DecodeStatus::Fail;
  return DecodeRegisterClass(Inst, (RegNo >> 1) + 24, Address, Decoder);
}

static DecodeStatus DecodeFPICRegisterClass(MCInst &Inst, uint64_t RegNo,
                                            uint64_t Address,
                                            const void *Decoder) {
  // The address-register encoding uses the same three FPU system registers.
  if (RegNo != 0b001 && RegNo != 0b010 && RegNo != 0b100)
    return DecodeStatus::Fail;
  return DecodeRegisterClass(Inst, (RegNo >> 1) + 24, Address, Decoder);
}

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
  case 0x803:
    if (!static_cast<const MCDisassembler *>(Decoder)
             ->getSubtargetInfo()
             .hasFeature(M68k::FeatureISA20))
      return DecodeStatus::Fail;
    Reg = M68k::MSP;
    break;
  case 0x801:
    Reg = M68k::VBR;
    break;
  case 0x800:
    Reg = M68k::USP;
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

static DecodeStatus DecodeFPUControlMask(MCInst &Inst, uint64_t Mask,
                                         int64_t Address,
                                         const MCDisassembler *Decoder) {
  if (!isUInt<3>(Mask) || Mask == 0)
    return DecodeStatus::Fail;
  Inst.addOperand(MCOperand::createImm(Mask));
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

static DecodeStatus DecodeARIDDisp16(MCInst &Inst, uint64_t Imm,
                                     uint64_t Address, const void *Decoder) {
  Inst.addOperand(MCOperand::createImm(static_cast<int16_t>(Imm)));
  return DecodeStatus::Success;
}

static DecodeStatus DecodeARIIBaseDisp8(MCInst &Inst, uint64_t Imm,
                                        uint64_t Address, const void *Decoder) {
  Inst.addOperand(MCOperand::createImm(static_cast<int8_t>(Imm)));
  return DecodeStatus::Success;
}

static DecodeStatus DecodeScale(MCInst &Inst, uint64_t Imm, uint64_t Address,
                                const void *Decoder) {
  assert(isUInt<2>(Imm));
  Inst.addOperand(MCOperand::createImm(1LL << Imm));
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

static void getARIIAddressOperands(const MCInst &Inst,
                                   SmallVectorImpl<unsigned> &Starts) {
  for (unsigned I = 0; I + 4 < Inst.getNumOperands(); ++I) {
    const MCOperand &DispOp = Inst.getOperand(I);
    const MCOperand &Base = Inst.getOperand(I + 1);
    const MCOperand &Index = Inst.getOperand(I + 2);
    const MCOperand &Scale = Inst.getOperand(I + 3);
    const MCOperand &IndexSize = Inst.getOperand(I + 4);
    if ((!DispOp.isImm() && !DispOp.isExpr()) || !Base.isReg() ||
        !M68k::AR32RegClass.contains(Base.getReg()) || !Index.isReg() ||
        !Scale.isImm() || !IndexSize.isImm())
      continue;
    Starts.push_back(I);
  }
}

static unsigned getMoveEAExtensionSize(unsigned Mode, unsigned Reg,
                                       unsigned MoveSize) {
  switch (Mode) {
  case 5:
  case 6:
    return 2;
  case 7:
    switch (Reg) {
    case 0:
    case 2:
    case 3:
      return 2;
    case 1:
      return 4;
    case 4:
      return alignTo(MoveSize, 2);
    }
    return 0;
  default:
    return 0;
  }
}

static bool isMoveOpcode(uint16_t Opcode) {
  unsigned TopNibble = Opcode >> 12;
  return TopNibble >= 1 && TopNibble <= 3;
}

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

  auto Decode = [&](MCInst &Decoded, ArrayRef<uint8_t> Input,
                    bool FPUControl = false) {
    auto MakeUp = [&](APInt &Insn, unsigned InstrBits) {
      unsigned Idx = Insn.getBitWidth() >> 3;
      unsigned RoundUp = alignTo(InstrBits, Align(16));
      if (RoundUp > Insn.getBitWidth())
        Insn = Insn.zext(RoundUp);
      RoundUp = RoundUp >> 3;
      // Missing extension words are zero-padded for table traversal. The
      // selected opcode's length is checked against Input after decoding.
      for (; Idx < RoundUp; Idx += 2) {
        if (Idx + 1 >= Input.size())
          break;
        Insn.insertBits(support::endian::read16be(&Input[Idx]), Idx * 8, 16);
      }
    };
    APInt Insn(16, support::endian::read16be(Input.data()));
    const uint8_t *Table = FPUControl ? DecoderTableFPUControl80
                                      : DecoderTable80;
    return decodeInstruction(Table, Decoded, Insn, Address, this, STI, MakeUp);
  };

  // First decode the fixed-width skeleton to learn the normal extension
  // length and its EA operands. Full-format base displacements add their
  // encoded word or long field immediately after each EA extension word.
  MCInst Probe;
  DecodeStatus Result = Decode(Probe, Bytes);
  if (Result == DecodeStatus::Fail) {
    // Displacement FMOVEM control masks overlap scalar FMOVE selectors. The
    // ordinary table decodes scalar FPCR/FPSR selectors first; use the
    // separate table only when no ordinary instruction matched.
    MCInst FPUControlProbe;
    DecodeStatus FPUControlResult = Decode(FPUControlProbe, Bytes, true);
    if (FPUControlResult != DecodeStatus::Fail) {
      Probe = std::move(FPUControlProbe);
      Result = FPUControlResult;
    }
  }
  if (Result == DecodeStatus::Fail ||
      (InstrLenTable[Probe.getOpcode()] >> 3) > Bytes.size()) {
    // Preserve the target's normal unknown-instruction advancement: consume
    // one opcode word, even when decoding failed or its extensions are short.
    Size = 2;
    return DecodeStatus::Fail;
  }
  unsigned StaticSize = InstrLenTable[Probe.getOpcode()] >> 3;
  uint16_t Opcode = support::endian::read16be(Bytes.data());
  SmallVector<unsigned, 2> ProbeARIIOperands;
  getARIIAddressOperands(Probe, ProbeARIIOperands);

  SmallVector<unsigned, 2> ExpectedEAOffsets;
  SmallVector<unsigned, 2> ExpectedTupleIndices;
  if (isMoveOpcode(Opcode)) {
    unsigned MoveSize = (Opcode >> 12) == 1 ? 1 : (Opcode >> 12) == 2 ? 4 : 2;
    unsigned SrcMode = (Opcode >> 3) & 7;
    unsigned SrcReg = Opcode & 7;
    unsigned DstMode = (Opcode >> 6) & 7;
    unsigned SrcExtension = getMoveEAExtensionSize(SrcMode, SrcReg, MoveSize);
    if (SrcMode == 6) {
      ExpectedEAOffsets.push_back(2);
      ExpectedTupleIndices.push_back(DstMode == 6 ? 1 : 0);
    }
    if (DstMode == 6) {
      ExpectedEAOffsets.push_back(2 + SrcExtension);
      ExpectedTupleIndices.push_back(0);
    }
  } else if (ProbeARIIOperands.size() == 1 && StaticSize >= 2) {
    ExpectedEAOffsets.push_back(StaticSize - 2);
    ExpectedTupleIndices.push_back(0);
  }

  struct FullDisp {
    unsigned Offset;
    unsigned Size;
    bool IndexSuppressed;
    bool Supported;
  };
  auto getFullDisp = [&](unsigned Offset, FullDisp &Disp) {
    uint16_t Ext = support::endian::read16be(Bytes.data() + Offset);
    unsigned DispFormat = (Ext >> 4) & 0x3;
    if (!(Ext & 0x0100))
      return false;
    unsigned Size = DispFormat == 0b10 ? 2U : DispFormat == 0b11 ? 4U : 0U;
    // Keep unsupported full-format forms recognizable so they cannot be
    // reinterpreted as brief-format EAs on 68020 and later. This decoder
    // supports direct indexed addressing, with the index optionally
    // suppressed, but not base suppression or memory indirect forms.
    bool Supported = !(Ext & 0x0080) && !(Ext & 0x000f) && Size != 0;
    Disp = {Offset, Size, bool(Ext & 0x0040), Supported};
    return true;
  };

  SmallVector<FullDisp, 4> Candidates;
  unsigned SearchEnd = std::min<unsigned>(Bytes.size(), StaticSize + 8);
  for (unsigned Offset = 2; Offset + 2 <= SearchEnd; Offset += 2) {
    FullDisp Candidate;
    if (getFullDisp(Offset, Candidate))
      Candidates.push_back(Candidate);
  }

  bool SawFullFormat = false;
  auto TryFullDisplacements = [&](ArrayRef<FullDisp> FullEAs) {
    if (FullEAs.empty() || FullEAs.size() > ExpectedEAOffsets.size() ||
        !STI.hasFeature(M68k::FeatureISA20))
      return false;

    unsigned DynamicSize = StaticSize;
    unsigned InsertedBytes = 0;
    SmallVector<unsigned, 2> StaticFullOffsets;
    for (unsigned I = 0; I != FullEAs.size(); ++I) {
      const FullDisp &EA = FullEAs[I];
      if (EA.Offset < InsertedBytes ||
          (I && EA.Offset < FullEAs[I - 1].Offset + 2 + FullEAs[I - 1].Size))
        return false;
      unsigned StaticOffset = EA.Offset - InsertedBytes;
      if (!is_contained(ExpectedEAOffsets, StaticOffset))
        return false;
      StaticFullOffsets.push_back(StaticOffset);
      InsertedBytes += EA.Size;
      DynamicSize += EA.Size;
    }

    // A full marker only counts when it occurs in an indexed EA extension
    // slot. This avoids treating an immediate or unrelated extension word as
    // a variable-length EA.
    for (unsigned Expected : ExpectedEAOffsets) {
      unsigned ExtraBeforeEA = 0;
      for (unsigned I = 0; I != StaticFullOffsets.size(); ++I)
        if (StaticFullOffsets[I] < Expected)
          ExtraBeforeEA += FullEAs[I].Size;
      unsigned DynamicEAOffset = Expected + ExtraBeforeEA;
      if (DynamicEAOffset + 2 > Bytes.size())
        return false;
      FullDisp Header;
      bool IsFull = getFullDisp(DynamicEAOffset, Header);
      bool IsSelected = is_contained(StaticFullOffsets, Expected);
      if (IsFull) {
        SawFullFormat = true;
        if (!IsSelected || !Header.Supported)
          return false;
        auto It = llvm::find(StaticFullOffsets, Expected);
        unsigned SelectedIndex = std::distance(StaticFullOffsets.begin(), It);
        if (Header.Size != FullEAs[SelectedIndex].Size ||
            Header.IndexSuppressed != FullEAs[SelectedIndex].IndexSuppressed)
          return false;
      } else if (IsSelected) {
        return false;
      }
    }
    if (Bytes.size() < DynamicSize)
      return false;

    SmallVector<uint8_t, 16> Compact(Bytes.begin(),
                                     Bytes.begin() + DynamicSize);
    for (auto I = FullEAs.rbegin(), E = FullEAs.rend(); I != E; ++I)
      Compact.erase(Compact.begin() + I->Offset + 2,
                    Compact.begin() + I->Offset + 2 + I->Size);

    // The shared brief-ARII decoder uses bit 8 as part of its synthetic
    // index-register code. In full format this bit is the format marker, so
    // clear it while decoding the compact instruction skeleton. The actual
    // base displacement and suppression state are restored below.
    for (unsigned StaticOffset : StaticFullOffsets) {
      uint16_t Ext = support::endian::read16be(Compact.data() + StaticOffset);
      support::endian::write16be(Compact.data() + StaticOffset, Ext & ~0x0100);
    }

    MCInst Decoded;
    if (Decode(Decoded, Compact) == DecodeStatus::Fail ||
        Decoded.getOpcode() != Probe.getOpcode() ||
        (InstrLenTable[Decoded.getOpcode()] >> 3) != StaticSize)
      return false;

    SmallVector<unsigned, 2> AddressOperands;
    getARIIAddressOperands(Decoded, AddressOperands);
    if (AddressOperands.size() != ExpectedEAOffsets.size())
      return false;

    for (unsigned I = 0; I != FullEAs.size(); ++I) {
      unsigned Expected = StaticFullOffsets[I];
      auto It = llvm::find(ExpectedEAOffsets, Expected);
      if (It == ExpectedEAOffsets.end())
        return false;
      unsigned ExpectedIndex = std::distance(ExpectedEAOffsets.begin(), It);
      unsigned TupleIndex = ExpectedTupleIndices[ExpectedIndex];
      if (TupleIndex >= AddressOperands.size())
        return false;

      unsigned OperandStart = AddressOperands[TupleIndex];
      MCOperand &DispOp = Decoded.getOperand(OperandStart);
      MCOperand &Index = Decoded.getOperand(OperandStart + 2);
      MCOperand &Scale = Decoded.getOperand(OperandStart + 3);
      MCOperand &IndexSize = Decoded.getOperand(OperandStart + 4);
      int32_t Disp;
      if (FullEAs[I].Size == 2)
        Disp = static_cast<int16_t>(
            support::endian::read16be(Bytes.data() + FullEAs[I].Offset + 2));
      else
        Disp = static_cast<int32_t>(
            support::endian::read32be(Bytes.data() + FullEAs[I].Offset + 2));
      DispOp = MCOperand::createImm(Disp);
      if (FullEAs[I].IndexSuppressed) {
        Index = MCOperand::createReg(MCRegister());
        Scale = MCOperand::createImm(1);
        IndexSize = MCOperand::createImm(0);
      } else {
        int64_t IndexSizeValue = IndexSize.getImm() & M68k::ARIIIndexSizeMask;
        IndexSizeValue |= FullEAs[I].Size == 2 ? M68k::ARIIBaseDispSizeWord
                                               : M68k::ARIIBaseDispSizeLong;
        IndexSize = MCOperand::createImm(IndexSizeValue);
      }
    }

    Instr = std::move(Decoded);
    Size = DynamicSize;
    return true;
  };

  for (unsigned I = 0; I != Candidates.size(); ++I) {
    if (TryFullDisplacements(ArrayRef<FullDisp>(&Candidates[I], 1)))
      return DecodeStatus::Success;
    for (unsigned J = I + 1; J != Candidates.size(); ++J) {
      FullDisp Both[] = {Candidates[I], Candidates[J]};
      if (TryFullDisplacements(Both))
        return DecodeStatus::Success;
    }
  }

  if (SawFullFormat) {
    Size = 2;
    return DecodeStatus::Fail;
  }

  Instr = std::move(Probe);
  Size = StaticSize;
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
