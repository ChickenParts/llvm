//===-- X86TargetObjectFile.cpp - X86 Object Info -------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "X86TargetObjectFile.h"
#include "X86IA16CallUtils.h"
#include "MCTargetDesc/X86MCAsmInfo.h"
#include "llvm/BinaryFormat/Dwarf.h"
#include "llvm/BinaryFormat/ELF.h"
#include "llvm/IR/Comdat.h"
#include "llvm/IR/GlobalVariable.h"
#include "llvm/IR/GlobalObject.h"
#include "llvm/MC/MCContext.h"
#include "llvm/MC/MCExpr.h"
#include "llvm/MC/MCSectionELF.h"
#include "llvm/MC/MCSymbolELF.h"
#include "llvm/MC/MCValue.h"
#include "llvm/Target/TargetMachine.h"

using namespace llvm;
using namespace dwarf;

const MCExpr *X86_64MachoTargetObjectFile::getTTypeGlobalReference(
    const GlobalValue *GV, unsigned Encoding, const TargetMachine &TM,
    MachineModuleInfo *MMI, MCStreamer &Streamer) const {

  // On Darwin/X86-64, we can reference dwarf symbols with foo@GOTPCREL+4, which
  // is an indirect pc-relative reference.
  if ((Encoding & DW_EH_PE_indirect) && (Encoding & DW_EH_PE_pcrel)) {
    const MCSymbol *Sym = TM.getSymbol(GV);
    const MCExpr *Res =
        MCSymbolRefExpr::create(Sym, X86::S_GOTPCREL, getContext());
    const MCExpr *Four = MCConstantExpr::create(4, getContext());
    return MCBinaryExpr::createAdd(Res, Four, getContext());
  }

  return TargetLoweringObjectFileMachO::getTTypeGlobalReference(
      GV, Encoding, TM, MMI, Streamer);
}

MCSymbol *X86_64MachoTargetObjectFile::getCFIPersonalitySymbol(
    const GlobalValue *GV, const TargetMachine &TM,
    MachineModuleInfo *MMI) const {
  return TM.getSymbol(GV);
}

const MCExpr *X86_64MachoTargetObjectFile::getIndirectSymViaGOTPCRel(
    const GlobalValue *GV, const MCSymbol *Sym, const MCValue &MV,
    int64_t Offset, MachineModuleInfo *MMI, MCStreamer &Streamer) const {
  // On Darwin/X86-64, we need to use foo@GOTPCREL+4 to access the got entry
  // from a data section. In case there's an additional offset, then use
  // foo@GOTPCREL+4+<offset>.
  unsigned FinalOff = Offset+MV.getConstant()+4;
  const MCExpr *Res =
      MCSymbolRefExpr::create(Sym, X86::S_GOTPCREL, getContext());
  const MCExpr *Off = MCConstantExpr::create(FinalOff, getContext());
  return MCBinaryExpr::createAdd(Res, Off, getContext());
}

X86ELFTargetObjectFile::X86ELFTargetObjectFile() {
  PLTRelativeSpecifier = X86::S_PLT;
}

void X86IA16ELFTargetObjectFile::initialize(MCContext &Ctx,
                                            const TargetMachine &TM,
                                            const Module &M) {
  X86ELFTargetObjectFile::initialize(Ctx, TM, M);
  // DOS has no separate read-only segment. All near data (including string
  // literals and const globals) lives in DGROUP alongside .data.  Redirect
  // .rodata (and mergeable-constant sections) to .data so the linker sees
  // a single data section.
  ReadOnlySection = DataSection;
  ReadOnly8Section = DataSection;
  ReadOnly16Section = DataSection;
  MergeableConst4Section = DataSection;
  MergeableConst8Section = DataSection;
  MergeableConst16Section = DataSection;
  MergeableConst32Section = DataSection;
}

MCSection *X86IA16ELFTargetObjectFile::SelectSectionForGlobal(
    const GlobalObject *GO, SectionKind Kind, const TargetMachine &TM) const {
  // A far function or object must be independently placeable in a DOS
  // segment. Do this here so native and LTO code generation agree even when
  // function/data sections were not explicitly requested by the frontend.
  if (TM.getTargetTriple().getOS() == Triple::MSDOS &&
      TM.getTargetTriple().isOSBinFormatELF() &&
      !Kind.isThreadLocal()) {
    StringRef Prefix;
    if (const auto *F = dyn_cast<Function>(GO)) {
      if (isIA16FarFunction(*F)) {
        Prefix = ".fartext.";
      }
    } else if (GO->getDataLayout().getPointerSizeInBits(GO->getAddressSpace()) ==
               32) {
      Prefix = Kind.isBSS() ? ".farbss." : ".fardata.";
    }
    if (!Prefix.empty()) {
      // Preserve the ordinary ELF policy for retain/used, COMDAT selection,
      // section properties and associated-symbol metadata. Only the name
      // changes to make the object independently placeable in a far bank.
      const auto *Section = static_cast<const MCSectionELF *>(
          X86ELFTargetObjectFile::SelectSectionForGlobal(GO, Kind, TM));
      return getContext().getELFSection(
          Prefix + GO->getName(), Section->getType(), Section->getFlags(),
          Section->getEntrySize(), Section->getGroup(), Section->isComdat(),
          Section->getUniqueID(),
          static_cast<const MCSymbolELF *>(Section->getLinkedToSymbol()));
    }
  }
  // On IA-16 (DOS), read-only data goes into .data (DGROUP), not .rodata.
  if (Kind.isReadOnly())
    return DataSection;
  return X86ELFTargetObjectFile::SelectSectionForGlobal(GO, Kind, TM);
}

MCSection *X86IA16ELFTargetObjectFile::getSectionForConstant(
    const DataLayout &DL, SectionKind Kind, const Constant *C,
    Align &Alignment, const Function *F) const {
  // All constants go into .data on IA-16 (DOS).
  return DataSection;
}

MCSection *X86IA16ELFTargetObjectFile::getSectionForConstant(
    const DataLayout &DL, SectionKind Kind, const Constant *C,
    Align &Alignment, const Function *F, StringRef SectionSuffix) const {
  // All constants go into .data on IA-16 (DOS), regardless of suffix.
  return DataSection;
}

const MCExpr *X86ELFTargetObjectFile::getDebugThreadLocalSymbol(
    const MCSymbol *Sym) const {
  return MCSymbolRefExpr::create(Sym, X86::S_DTPOFF, getContext());
}

const MCExpr *X86_64ELFTargetObjectFile::getIndirectSymViaGOTPCRel(
    const GlobalValue *GV, const MCSymbol *Sym, const MCValue &MV,
    int64_t Offset, MachineModuleInfo *MMI, MCStreamer &Streamer) const {
  int64_t FinalOffset = Offset + MV.getConstant();
  const MCExpr *Res =
      MCSymbolRefExpr::create(Sym, X86::S_GOTPCREL, getContext());
  const MCExpr *Off = MCConstantExpr::create(FinalOffset, getContext());
  return MCBinaryExpr::createAdd(Res, Off, getContext());
}
