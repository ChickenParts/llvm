//===-- M68kMCCodeEmitter.cpp - Convert M68k code emitter -------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
///
/// \file
/// This file contains definitions for M68k code emitter.
///
//===----------------------------------------------------------------------===//

#include "MCTargetDesc/M68kMCCodeEmitter.h"
#include "MCTargetDesc/M68kBaseInfo.h"
#include "MCTargetDesc/M68kFixupKinds.h"
#include "MCTargetDesc/M68kMCTargetDesc.h"

#include "llvm/ADT/STLExtras.h"
#include "llvm/MC/MCCodeEmitter.h"
#include "llvm/MC/MCContext.h"
#include "llvm/MC/MCExpr.h"
#include "llvm/MC/MCInst.h"
#include "llvm/MC/MCInstrInfo.h"
#include "llvm/MC/MCRegisterInfo.h"
#include "llvm/MC/MCSubtargetInfo.h"
#include "llvm/MC/MCSymbol.h"
#include "llvm/MC/MCValue.h"
#include "llvm/Support/Debug.h"
#include "llvm/Support/EndianStream.h"
#include "llvm/Support/MathExtras.h"
#include "llvm/Support/raw_ostream.h"
#include <type_traits>

using namespace llvm;

#define DEBUG_TYPE "m68k-mccodeemitter"

namespace {
class M68kMCCodeEmitter : public MCCodeEmitter {
  struct ARIIBaseDispSite {
    unsigned OpIdx;
    unsigned InsertPos;
    unsigned Size;
  };

  M68kMCCodeEmitter(const M68kMCCodeEmitter &) = delete;
  void operator=(const M68kMCCodeEmitter &) = delete;
  const MCInstrInfo &MCII;
  MCContext &Ctx;
  mutable SmallVector<ARIIBaseDispSite, 2> ARIIBaseDispSites;

  void getBinaryCodeForInstr(const MCInst &MI, SmallVectorImpl<MCFixup> &Fixups,
                             APInt &Inst, APInt &Scratch,
                             const MCSubtargetInfo &STI) const;

  void getMachineOpValue(const MCInst &MI, const MCOperand &Op,
                         unsigned InsertPos, APInt &Value,
                         SmallVectorImpl<MCFixup> &Fixups,
                         const MCSubtargetInfo &STI) const;

  template <unsigned Size>
  void encodeRelocImm(const MCInst &MI, unsigned OpIdx, unsigned InsertPos,
                      APInt &Value, SmallVectorImpl<MCFixup> &Fixups,
                      const MCSubtargetInfo &STI) const;

  template <unsigned Size>
  void encodeImmediate(const MCInst &MI, unsigned OpIdx, unsigned InsertPos,
                       APInt &Value, SmallVectorImpl<MCFixup> &Fixups,
                       const MCSubtargetInfo &STI) const;

  template <unsigned Size>
  void encodeSunPCIBDDisp(const MCInst &MI, unsigned OpIdx,
                          unsigned InsertPos, APInt &Value,
                          SmallVectorImpl<MCFixup> &Fixups,
                          const MCSubtargetInfo &STI) const;

  template <unsigned Size>
  void encodePCRelImm(const MCInst &MI, unsigned OpIdx, unsigned InsertPos,
                      APInt &Value, SmallVectorImpl<MCFixup> &Fixups,
                      const MCSubtargetInfo &STI) const;

  void encodePCIndexDisp8(const MCInst &MI, unsigned OpIdx,
                          unsigned InsertPos, APInt &Value,
                          SmallVectorImpl<MCFixup> &Fixups,
                          const MCSubtargetInfo &STI) const;

  void encodePCRelBranch8(const MCInst &MI, unsigned OpIdx,
                          unsigned InsertPos, APInt &Value,
                          SmallVectorImpl<MCFixup> &Fixups,
                          const MCSubtargetInfo &STI) const;

  void encodePCRelBaseDisp32(const MCInst &MI, unsigned OpIdx,
                             unsigned InsertPos, APInt &Value,
                             SmallVectorImpl<MCFixup> &Fixups,
                             const MCSubtargetInfo &STI) const;

  void encodeFPSYSSelect(const MCInst &MI, unsigned OpIdx, unsigned InsertPos,
                         APInt &Value, SmallVectorImpl<MCFixup> &Fixups,
                         const MCSubtargetInfo &STI) const;

  void encodeInverseMoveMask(const MCInst &MI, unsigned OpIdx,
                             unsigned InsertPos, APInt &Value,
                             SmallVectorImpl<MCFixup> &Fixups,
                             const MCSubtargetInfo &STI) const;

  void encodeInverseFPMoveMask(const MCInst &MI, unsigned OpIdx,
                               unsigned InsertPos, APInt &Value,
                               SmallVectorImpl<MCFixup> &Fixups,
                               const MCSubtargetInfo &STI) const;

  void encodeScale(const MCInst &MI, unsigned OpIdx, unsigned InsertPos,
                   APInt &Value, SmallVectorImpl<MCFixup> &Fixups,
                   const MCSubtargetInfo &STI) const;

  void encodeARIIFormat(const MCInst &MI, unsigned OpIdx, unsigned InsertPos,
                        APInt &Value, SmallVectorImpl<MCFixup> &Fixups,
                        const MCSubtargetInfo &STI) const;

  void encodeARIIBaseDisp8(const MCInst &MI, unsigned OpIdx, unsigned InsertPos,
                           APInt &Value, SmallVectorImpl<MCFixup> &Fixups,
                           const MCSubtargetInfo &STI) const;

  void encodeIndexSuppress(const MCInst &MI, unsigned OpIdx, unsigned InsertPos,
                           APInt &Value, SmallVectorImpl<MCFixup> &Fixups,
                           const MCSubtargetInfo &STI) const;

public:
  M68kMCCodeEmitter(const MCInstrInfo &mcii, MCContext &ctx)
      : MCII(mcii), Ctx(ctx) {}

  ~M68kMCCodeEmitter() override {}

  void encodeInstruction(const MCInst &MI, SmallVectorImpl<char> &CB,
                         SmallVectorImpl<MCFixup> &Fixups,
                         const MCSubtargetInfo &STI) const override;
};

} // end anonymous namespace

#include "M68kGenMCCodeEmitter.inc"

// Select the proper unsigned integer type from a bit size.
template <unsigned Size> struct select_uint_t {
  using type = typename std::conditional<
      Size == 8, uint8_t,
      typename std::conditional<
          Size == 16, uint16_t,
          typename std::conditional<Size == 32, uint32_t,
                                    uint64_t>::type>::type>::type;
};

// Figure out which byte we're at in big endian mode.
template <unsigned Size> static unsigned getBytePosition(unsigned BitPos) {
  if (Size % 16) {
    return static_cast<unsigned>(BitPos / 8 + ((BitPos & 0b1111) < 8 ? 1 : -1));
  } else {
    assert(!(BitPos & 0b1111) && "Not aligned to word boundary?");
    return BitPos / 8;
  }
}

static void addFixup(SmallVectorImpl<MCFixup> &Fixups, uint32_t Offset,
                     const MCExpr *Value, uint16_t Kind, bool PCRel = false) {
  Fixups.push_back(MCFixup::create(Offset, Value, Kind, PCRel));
}

// We need special handlings for relocatable & pc-relative operands that are
// larger than a word.
// A M68k instruction is aligned by word (16 bits). That means, 32-bit
// (& 64-bit) immediate values are separated into hi & lo words and placed
// at lower & higher addresses, respectively. For immediate values that can
// be easily expressed in TG, we explicitly rotate the word ordering like
// this:
// ```
// (ascend (slice "$imm", 31, 16), (slice "$imm", 15, 0))
// ```
// For operands that call into encoder functions, we need to use the `swapWord`
// function to assure the correct word ordering on LE host. Note that
// M68kMCCodeEmitter does massage _byte_ ordering of the final encoded
// instruction but it assumes everything aligns on word boundaries. So things
// will go wrong if we don't take care of the _word_ ordering here.
template <unsigned Size>
void M68kMCCodeEmitter::encodeRelocImm(const MCInst &MI, unsigned OpIdx,
                                       unsigned InsertPos, APInt &Value,
                                       SmallVectorImpl<MCFixup> &Fixups,
                                       const MCSubtargetInfo &STI) const {
  using value_t = typename select_uint_t<Size>::type;
  const MCOperand &MCO = MI.getOperand(OpIdx);
  if (MCO.isImm()) {
    Value |= M68k::swapWord<value_t>(static_cast<value_t>(MCO.getImm()));
  } else if (MCO.isExpr()) {
    const MCExpr *Expr = MCO.getExpr();

    // Absolute address
    int64_t Addr;
    if (Expr->evaluateAsAbsolute(Addr)) {
      Value |= M68k::swapWord<value_t>(static_cast<value_t>(Addr));
      return;
    }

    // Relocatable address
    unsigned InsertByte = getBytePosition<Size>(InsertPos);
    addFixup(Fixups, InsertByte, Expr, MCFixup::getDataKindForSize(Size / 8));
  }
}

template <unsigned Size>
void M68kMCCodeEmitter::encodeImmediate(
    const MCInst &MI, unsigned OpIdx, unsigned InsertPos, APInt &Value,
    SmallVectorImpl<MCFixup> &Fixups, const MCSubtargetInfo &STI) const {
  static_assert(Size == 8 || Size == 16 || Size == 32,
                "M68k immediate fields are byte, word, or long");
  using value_t = typename select_uint_t<Size>::type;
  const MCOperand &MCO = MI.getOperand(OpIdx);

  if (MCO.isImm()) {
    int64_t Imm = MCO.getImm();
    if (!isIntN(Size, Imm) && !isUIntN(Size, static_cast<uint64_t>(Imm))) {
      Ctx.reportError(MI.getLoc(), "immediate operand out of range");
      return;
    }
    Value |= M68k::swapWord<value_t>(static_cast<value_t>(Imm));
    return;
  }

  if (!MCO.isExpr())
    return;

  const MCExpr *Expr = MCO.getExpr();
  int64_t Absolute;
  if (Expr->evaluateAsAbsolute(Absolute)) {
    if (!isIntN(Size, Absolute) &&
        !isUIntN(Size, static_cast<uint64_t>(Absolute))) {
      Ctx.reportError(Expr->getLoc(), "immediate operand out of range");
      return;
    }
    Value |= M68k::swapWord<value_t>(static_cast<value_t>(Absolute));
    return;
  }

  unsigned InsertByte = getBytePosition<Size>(InsertPos);
  constexpr unsigned Kind =
      Size == 8    ? M68k::fixup_M68k_Immediate8
      : Size == 16 ? M68k::fixup_M68k_Immediate16
                   : M68k::fixup_M68k_Immediate32;
  addFixup(Fixups, InsertByte, Expr, Kind);
}

template <unsigned Size>
void M68kMCCodeEmitter::encodeSunPCIBDDisp(
    const MCInst &MI, unsigned OpIdx, unsigned InsertPos, APInt &Value,
    SmallVectorImpl<MCFixup> &Fixups, const MCSubtargetInfo &STI) const {
  static_assert(Size == 16 || Size == 32,
                "Sun PC-index base displacements are word or long");
  using value_t = typename select_uint_t<Size>::type;
  const MCOperand &MCO = MI.getOperand(OpIdx);
  if (MCO.isImm()) {
    Value |= M68k::swapWord<value_t>(static_cast<value_t>(MCO.getImm()));
  } else if (MCO.isExpr()) {
    const MCExpr *Expr = MCO.getExpr();

    // Absolute values are range-checked by the Sun operand matcher. Keep
    // unresolved expressions in a target fixup so the backend can apply the
    // same width check after forward label differences have been resolved.
    int64_t Addr;
    if (Expr->evaluateAsAbsolute(Addr)) {
      Value |= M68k::swapWord<value_t>(static_cast<value_t>(Addr));
      return;
    }

    unsigned InsertByte = getBytePosition<Size>(InsertPos);
    constexpr unsigned Kind =
        Size == 16 ? M68k::fixup_M68k_SunPCIBD16
                   : M68k::fixup_M68k_SunPCIBD32;
    addFixup(Fixups, InsertByte, Expr, Kind);
  }
}

template <unsigned Size>
void M68kMCCodeEmitter::encodePCRelImm(const MCInst &MI, unsigned OpIdx,
                                       unsigned InsertPos, APInt &Value,
                                       SmallVectorImpl<MCFixup> &Fixups,
                                       const MCSubtargetInfo &STI) const {
  const MCOperand &MCO = MI.getOperand(OpIdx);
  if (MCO.isImm()) {
    using value_t = typename select_uint_t<Size>::type;
    Value |= M68k::swapWord<value_t>(static_cast<value_t>(MCO.getImm()));
  } else if (MCO.isExpr()) {
    const MCExpr *Expr = MCO.getExpr();
    unsigned InsertByte = getBytePosition<Size>(InsertPos);

    // Special handlings for sizes smaller than a word.
    if (Size < 16) {
      int LabelOffset = 0;
      if (InsertPos < 16)
        // If the patch point is at the first word, PC is pointing at the
        // next word.
        LabelOffset = InsertByte - 2;
      else if (InsertByte % 2)
        // Otherwise the PC is pointing at the first byte of this word.
        // So we need to consider the offset between PC and the fixup byte.
        LabelOffset = 1;

      if (LabelOffset)
        Expr = MCBinaryExpr::createAdd(
            Expr, MCConstantExpr::create(LabelOffset, Ctx), Ctx);
    }

    addFixup(Fixups, InsertByte, Expr, MCFixup::getDataKindForSize(Size / 8),
             true);
  }
}

void M68kMCCodeEmitter::encodePCIndexDisp8(
    const MCInst &MI, unsigned OpIdx, unsigned InsertPos, APInt &Value,
    SmallVectorImpl<MCFixup> &Fixups, const MCSubtargetInfo &STI) const {
  const MCOperand &MCO = MI.getOperand(OpIdx);
  if (MCO.isExpr()) {
    // A symbol difference is already a numeric displacement. Keep it separate
    // from a single-symbol PC target, which must use the normal PC-relative
    // fixup and its field-to-PC base adjustment.
    MCValue Evaluated;
    if (MCO.getExpr()->evaluateAsRelocatable(Evaluated, nullptr) &&
        Evaluated.getSubSym()) {
      addFixup(Fixups, getBytePosition<8>(InsertPos), MCO.getExpr(),
               M68k::fixup_M68k_PCIndexDisp8, true);
      return;
    }
  }

  encodePCRelImm<8>(MI, OpIdx, InsertPos, Value, Fixups, STI);
}

void M68kMCCodeEmitter::encodePCRelBranch8(
    const MCInst &MI, unsigned OpIdx, unsigned InsertPos, APInt &Value,
    SmallVectorImpl<MCFixup> &Fixups, const MCSubtargetInfo &STI) const {
  const MCOperand &MCO = MI.getOperand(OpIdx);
  if (MCO.isImm()) {
    addFixup(Fixups, getBytePosition<8>(InsertPos),
             MCConstantExpr::create(MCO.getImm(), Ctx),
             M68k::fixup_M68k_Branch8);
  } else if (MCO.isExpr()) {
    const MCExpr *Expr = MCO.getExpr();
    unsigned InsertByte = getBytePosition<8>(InsertPos);

    // In a byte branch, the PC base is the next instruction word. Account for
    // the difference between that base and the byte containing the fixup.
    int LabelOffset = InsertPos < 16 ? static_cast<int>(InsertByte) - 2 : 1;
    if (LabelOffset)
      Expr = MCBinaryExpr::createAdd(
          Expr, MCConstantExpr::create(LabelOffset, Ctx), Ctx);

    addFixup(Fixups, InsertByte, Expr, M68k::fixup_M68k_Branch8, true);
  }
}

void M68kMCCodeEmitter::encodePCRelBaseDisp32(
    const MCInst &MI, unsigned OpIdx, unsigned InsertPos, APInt &Value,
    SmallVectorImpl<MCFixup> &Fixups, const MCSubtargetInfo &STI) const {
  const MCOperand &MCO = MI.getOperand(OpIdx);
  if (MCO.isImm()) {
    Value |= M68k::swapWord<uint32_t>(static_cast<uint32_t>(MCO.getImm()));
  } else if (MCO.isExpr()) {
    // A full-format PC-indexed EA uses the address of its extension word as
    // the PC base. The base displacement follows that word, so its fixup is
    // two bytes after the architectural PC base. Branch displacements use a
    // different base and continue through encodePCRelImm.
    const MCExpr *Expr = MCBinaryExpr::createAdd(
        MCO.getExpr(), MCConstantExpr::create(2, Ctx), Ctx);
    unsigned InsertByte = getBytePosition<32>(InsertPos);
    addFixup(Fixups, InsertByte, Expr, MCFixup::getDataKindForSize(4), true);
  }
}

void M68kMCCodeEmitter::encodeFPSYSSelect(const MCInst &MI, unsigned OpIdx,
                                          unsigned InsertPos, APInt &Value,
                                          SmallVectorImpl<MCFixup> &Fixups,
                                          const MCSubtargetInfo &STI) const {
  MCRegister FPSysReg = MI.getOperand(OpIdx).getReg();
  switch (FPSysReg) {
  case M68k::FPC:
    Value = 0b100;
    break;
  case M68k::FPS:
    Value = 0b010;
    break;
  case M68k::FPIAR:
    Value = 0b001;
    break;
  default:
    llvm_unreachable("Unrecognized FPSYS register");
  }
}

void M68kMCCodeEmitter::encodeInverseMoveMask(
    const MCInst &MI, unsigned OpIdx, unsigned InsertPos, APInt &Value,
    SmallVectorImpl<MCFixup> &Fixups, const MCSubtargetInfo &STI) const {
  const MCOperand &Op = MI.getOperand(OpIdx);
  uint16_t Mask = static_cast<uint16_t>(Op.getImm());
  Value = (Op.getImm() & M68k::MoveMaskLiteralMarker)
              ? Mask
              : llvm::reverseBits<uint16_t>(Mask);
}

void M68kMCCodeEmitter::encodeInverseFPMoveMask(
    const MCInst &MI, unsigned OpIdx, unsigned InsertPos, APInt &Value,
    SmallVectorImpl<MCFixup> &Fixups, const MCSubtargetInfo &STI) const {
  const MCOperand &Op = MI.getOperand(OpIdx);
  Value = llvm::reverseBits<uint8_t>(static_cast<uint8_t>(Op.getImm()));
}

void M68kMCCodeEmitter::encodeScale(const MCInst &MI, unsigned OpIdx,
                                    unsigned InsertPos, APInt &Value,
                                    SmallVectorImpl<MCFixup> &Fixups,
                                    const MCSubtargetInfo &STI) const {
  const MCOperand &Op = MI.getOperand(OpIdx);
  int64_t ScaleImm = Op.getImm();
  assert(ScaleImm >= 1 && ScaleImm <= 8 && isPowerOf2_64(ScaleImm));
  Value.clearAllBits();
  Value |= Log2_64(ScaleImm);
}

void M68kMCCodeEmitter::encodeARIIFormat(const MCInst &MI, unsigned OpIdx,
                                         unsigned InsertPos, APInt &Value,
                                         SmallVectorImpl<MCFixup> &Fixups,
                                         const MCSubtargetInfo &STI) const {
  const MCOperand &IndexSize = MI.getOperand(OpIdx + 2);
  Value = !MI.getOperand(OpIdx).getReg().isValid() ||
          (IndexSize.getImm() & M68k::ARIIBaseDispSizeMask) != 0;
}

void M68kMCCodeEmitter::encodeARIIBaseDisp8(const MCInst &MI, unsigned OpIdx,
                                            unsigned InsertPos, APInt &Value,
                                            SmallVectorImpl<MCFixup> &Fixups,
                                            const MCSubtargetInfo &STI) const {
  const MCOperand &Index = MI.getOperand(OpIdx + 2);
  unsigned DispSize =
      MI.getOperand(OpIdx + 4).getImm() & M68k::ARIIBaseDispSizeMask;
  if (!Index.getReg().isValid()) {
    // Index-suppressed full-format EA with a 32-bit base displacement.
    Value = 0x70;
    ARIIBaseDispSites.push_back({OpIdx, InsertPos, 4});
    return;
  }

  if (DispSize == M68k::ARIIBaseDispSizeWord ||
      DispSize == M68k::ARIIBaseDispSizeLong) {
    unsigned Size = DispSize == M68k::ARIIBaseDispSizeWord ? 2 : 4;
    Value = Size == 2 ? 0x20 : 0x30;
    ARIIBaseDispSites.push_back({OpIdx, InsertPos, Size});
    return;
  }
  encodeRelocImm<8>(MI, OpIdx, InsertPos, Value, Fixups, STI);
}

void M68kMCCodeEmitter::encodeIndexSuppress(const MCInst &MI, unsigned OpIdx,
                                            unsigned InsertPos, APInt &Value,
                                            SmallVectorImpl<MCFixup> &Fixups,
                                            const MCSubtargetInfo &STI) const {
  // We suppress the index (i.e. IS = 1) if the index register is NoReg.
  const MCOperand &Op = MI.getOperand(OpIdx);
  MCRegister IndexReg = Op.getReg();
  // We use a special 5-bit "register" binary for index register: the [0, 3]
  // bits carry the actual index register encoding, while bit 4 goes to the
  // index suppress bit in the instruction.
  Value.setBitVal(/*Pos=*/4, !IndexReg.isValid());
}

void M68kMCCodeEmitter::getMachineOpValue(const MCInst &MI, const MCOperand &Op,
                                          unsigned InsertPos, APInt &Value,
                                          SmallVectorImpl<MCFixup> &Fixups,
                                          const MCSubtargetInfo &STI) const {
  // Register
  if (Op.isReg()) {
    MCRegister Reg = Op.getReg();
    // NoReg means that we're ignoring it.
    if (!Reg.isValid())
      return;
    const auto *RI = Ctx.getRegisterInfo();
    unsigned RegEncoding = RI->getEncodingValue(Reg);
    // USP has no MOVEC number in its global register encoding because MOVE
    // USP encodes the register implicitly. MOVEC assigns USP control number
    // 0x800, so apply that instruction-specific value here.
    if (Reg == M68k::USP &&
        (MI.getOpcode() == M68k::MOVECControl_Rn ||
         MI.getOpcode() == M68k::MOVEC_Rn_Control))
      RegEncoding = 0x800;
    Value |= RegEncoding;
    // Setup the D/A bit
    if (M68kII::isAddressRegister(Reg))
      Value |= 0b1000;
  } else if (Op.isImm()) {
    // Immediate
    Value |= static_cast<uint64_t>(Op.getImm());
  } else if (Op.isExpr()) {
    // Absolute address
    int64_t Addr;
    if (!Op.getExpr()->evaluateAsAbsolute(Addr))
      report_fatal_error("Unsupported asm expression. Only absolute address "
                         "can be placed here.");
    Value |= static_cast<uint64_t>(Addr);
  } else {
    llvm_unreachable("Unsupported operand type");
  }
}

void M68kMCCodeEmitter::encodeInstruction(const MCInst &MI,
                                          SmallVectorImpl<char> &CB,
                                          SmallVectorImpl<MCFixup> &Fixups,
                                          const MCSubtargetInfo &STI) const {
  LLVM_DEBUG(dbgs() << "EncodeInstruction: " << MCII.getName(MI.getOpcode())
                    << "(" << MI.getOpcode() << ")\n");
  (void)MCII;

  if (MI.getOpcode() == M68k::FARBRANCH) {
    // The veneer uses eight transient stack bytes. SUBQ on an address
    // register, MOVEM, LEA and ADDA preserve CCR; RTS restores SP exactly.
    // An asynchronous unwind sampled within this sequence does not have a
    // separate CFI row for the temporary stack adjustment.
    unsigned Cond = MI.getOperand(1).getImm();
    if (Cond) {
      CB.push_back(static_cast<char>(0x60 | Cond));
      CB.push_back(28); // Skip the entire veneer when the inverse is true.
    }
    unsigned Base = CB.size();
    static constexpr unsigned char Code[] = {
        0x59, 0x8f,                         // subq.l #4,sp
        0x48, 0xe7, 0x00, 0x80,             // movem.l a0,-(sp)
        0x41, 0xfa, 0x00, 0x00,             // lea (0,pc),a0
        0xd1, 0xfc, 0x00, 0x00, 0x00, 0x00, // adda.l #disp,a0
        0x48, 0xef, 0x01, 0x00, 0x00, 0x04, // movem.l a0,(4,sp)
        0x4c, 0xdf, 0x01, 0x00,             // movem.l (sp)+,a0
        0x4e, 0x75};                        // rts
    CB.append(reinterpret_cast<const char *>(Code),
              reinterpret_cast<const char *>(Code) + sizeof(Code));
    assert(MI.getOperand(0).isExpr() && "expected a branch target");
    const MCExpr *Target = MCBinaryExpr::createAdd(
        MI.getOperand(0).getExpr(), MCConstantExpr::create(4, Ctx), Ctx);
    // The immediate's relocation field is four bytes after LEA's PC base.
    addFixup(Fixups, Base + 12, Target, FK_Data_4, true);
    return;
  }

  // Try using the new method first.
  assert(ARIIBaseDispSites.empty() && "stale M68k full displacement site");
  APInt EncodedInst(16, 0U);
  APInt Scratch(64, 0U); // One APInt word is enough.
  getBinaryCodeForInstr(MI, Fixups, EncodedInst, Scratch, STI);

  unsigned InstSize = EncodedInst.getBitWidth();
  SmallVector<char, 16> InstBytes;
  for (unsigned i = 0; i != InstSize; i += 16)
    support::endian::write<uint16_t>(
        InstBytes,
        static_cast<uint16_t>(EncodedInst.extractBitsAsZExtValue(16, i)),
        llvm::endianness::big);

  llvm::sort(ARIIBaseDispSites,
             [](const ARIIBaseDispSite &L, const ARIIBaseDispSite &R) {
               return L.InsertPos < R.InsertPos;
             });
  unsigned InsertedBytes = 0;
  for (const ARIIBaseDispSite &Site : ARIIBaseDispSites) {
    const MCOperand &Disp = MI.getOperand(Site.OpIdx);
    uint32_t EncodedDisp = 0;
    bool HasAbsoluteValue = Disp.isImm();
    int64_t AbsoluteValue = Disp.isImm() ? Disp.getImm() : 0;
    if (Disp.isExpr())
      HasAbsoluteValue = Disp.getExpr()->evaluateAsAbsolute(AbsoluteValue);

    if (HasAbsoluteValue)
      EncodedDisp = static_cast<uint32_t>(AbsoluteValue);

    unsigned InsertOffset = Site.InsertPos / 8 + 2 + InsertedBytes;
    assert(Site.InsertPos % 8 == 0 && InsertOffset <= InstBytes.size() &&
           "invalid M68k full displacement insertion point");
    for (MCFixup &Fixup : Fixups)
      if (Fixup.getOffset() >= InsertOffset)
        Fixup.setOffset(Fixup.getOffset() + Site.Size);

    InstBytes.insert(InstBytes.begin() + InsertOffset, Site.Size, 0);
    for (unsigned I = 0; I != Site.Size; ++I)
      InstBytes[InsertOffset + I] =
          static_cast<char>(EncodedDisp >> (8 * (Site.Size - I - 1)));

    if (!HasAbsoluteValue)
      Fixups.push_back(MCFixup::create(InsertOffset, Disp.getExpr(),
                                       MCFixup::getDataKindForSize(Site.Size)));
    InsertedBytes += Site.Size;
  }

  CB.append(InstBytes.begin(), InstBytes.end());
  ARIIBaseDispSites.clear();
}

MCCodeEmitter *llvm::createM68kMCCodeEmitter(const MCInstrInfo &MCII,
                                             MCContext &Ctx) {
  return new M68kMCCodeEmitter(MCII, Ctx);
}
