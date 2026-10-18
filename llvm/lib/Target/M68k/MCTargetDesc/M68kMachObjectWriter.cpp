//===-- M68kMachObjectWriter.cpp - M68k Mach-O Writer ----------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "M68kMCAsmInfo.h"
#include "M68kFixupKinds.h"
#include "M68kMCTargetDesc.h"

#include "llvm/ADT/StringSwitch.h"
#include "llvm/BinaryFormat/MachO.h"
#include "llvm/MC/MCAssembler.h"
#include "llvm/MC/MCContext.h"
#include "llvm/MC/MCMachObjectWriter.h"
#include "llvm/MC/MCValue.h"
#include "llvm/Support/MathExtras.h"

using namespace llvm;

namespace {

class M68kMachObjectWriter : public MCMachObjectTargetWriter {
  bool IsNeXTStep;

public:
  explicit M68kMachObjectWriter(StringRef CPU, bool IsNeXTStep)
      : MCMachObjectTargetWriter(
            /*Is64Bit=*/false, MachO::CPU_TYPE_MC680x0,
            StringSwitch<uint32_t>(CPU)
                .Cases({"M68040", "m68040", "68040"},
                       MachO::CPU_SUBTYPE_MC68040)
                .Default(MachO::CPU_SUBTYPE_MC68030)),
        IsNeXTStep(IsNeXTStep) {}

  uint32_t getSectionFlagsForOutput(uint32_t Flags) const override {
    if (IsNeXTStep)
      Flags &= ~(MachO::S_ATTR_PURE_INSTRUCTIONS |
                 MachO::S_ATTR_SOME_INSTRUCTIONS);
    return Flags;
  }

  bool supportsDysymtab() const override { return !IsNeXTStep; }

  void recordRelocation(MachObjectWriter *Writer, MCAssembler &Asm,
                        const MCFragment *Fragment, const MCFixup &Fixup,
                        MCValue Target, uint64_t &FixedValue) override {
    unsigned Log2Size;
    switch (Fixup.getKind()) {
    case FK_Data_1:
    case M68k::fixup_M68k_Branch8:
    case M68k::fixup_M68k_PCIndexDisp8:
    case M68k::fixup_M68k_Immediate8:
      Log2Size = 0;
      break;
    case FK_Data_2:
    case M68k::fixup_M68k_SunPCIBD16:
    case M68k::fixup_M68k_Immediate16:
      Log2Size = 1;
      break;
    case FK_Data_4:
    case M68k::fixup_M68k_SunPCIBD32:
    case M68k::fixup_M68k_Immediate32:
      Log2Size = 2;
      break;
    default:
      reportError(Fixup.getLoc(), "unsupported M68k Mach-O fixup kind");
      return;
    }

    if (Target.getSpecifier() != M68k::S_None) {
      reportError(Fixup.getLoc(),
                  "unsupported M68k Mach-O relocation modifier");
      return;
    }
    if (Target.getSubSym()) {
      reportError(Fixup.getLoc(),
                  "unsupported M68k Mach-O symbol difference relocation");
      return;
    }

    const MCSymbol *Symbol = Target.getAddSym();
    const MCSymbol *RelSymbol = nullptr;
    unsigned Index = 0;
    if (Symbol) {
      if (Symbol->isVariable()) {
        MCValue Value;
        if (Symbol->getVariableValue()->evaluateAsRelocatable(Value, &Asm) &&
            Value.isAbsolute()) {
          FixedValue = Value.getConstant();
          return;
        }
        reportError(Fixup.getLoc(), "unsupported M68k Mach-O variable relocation");
        return;
      }
      if (Writer->doesSymbolRequireExternRelocation(*Symbol)) {
        RelSymbol = Symbol;
        // A defined external symbol's offset is already present in the
        // assembler's fixup value. The external relocation resolves the
        // symbol itself, so keep only the expression addend in the field.
        if (!Symbol->isUndefined())
          FixedValue -= Asm.getSymbolOffset(*Symbol);
      } else if (Symbol->isInSection()) {
        const MCSection &Sec = Symbol->getSection();
        Index = Sec.getOrdinal() + 1;
        FixedValue += Writer->getSectionAddress(&Sec);
      } else {
        reportError(Fixup.getLoc(),
                    "unsupported M68k Mach-O relocation of symbol '" +
                        Symbol->getName() + "'");
        return;
      }
    } else if (!Target.isAbsolute()) {
      reportError(Fixup.getLoc(), "unsupported M68k Mach-O relocation");
      return;
    }

    if (Fixup.isPCRel())
      FixedValue -= Writer->getSectionAddress(Fragment->getParent());

    // Mach-O stores a PC-relative relocation addend in the fixup field. The
    // linker sign-extends that field when recovering the addend, so values
    // outside the signed field range cannot be represented without changing
    // the relocation's meaning.
    if (Fixup.isPCRel() &&
        !isIntN(8u << Log2Size, static_cast<int64_t>(FixedValue))) {
      reportError(Fixup.getLoc(),
                  "PC-relative relocation addend out of range");
      return;
    }

    if (Index > 0x00ffffff) {
      reportError(Fixup.getLoc(),
                  "M68k Mach-O relocation section index is out of range");
      return;
    }

    MachO::any_relocation_info MRE;
    MRE.r_word0 = Asm.getFragmentOffset(*Fragment) + Fixup.getOffset();
    // M68k Mach-O stores relocation_info bitfields in the final byte of the
    // big-endian second word; the common writer inserts an external symbol
    // index into the high 24 bits when RelSymbol is non-null.
    MRE.r_word1 = (Index << 8) | (unsigned(Fixup.isPCRel()) << 7) |
                  (Log2Size << 5) | MachO::GENERIC_RELOC_VANILLA;
    Writer->addRelocation(RelSymbol, Fragment->getParent(), MRE);
  }
};

} // namespace

std::unique_ptr<MCObjectTargetWriter>
llvm::createM68kMachObjectWriter(StringRef CPU, bool IsNeXTStep) {
  return std::make_unique<M68kMachObjectWriter>(CPU, IsNeXTStep);
}
