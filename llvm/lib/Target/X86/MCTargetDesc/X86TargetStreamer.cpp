//===- X86TargetStreamer.cpp - X86 target streamer support ---------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "X86TargetStreamer.h"
#include "llvm/ADT/SmallString.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/BinaryFormat/ELF.h"
#include "llvm/BinaryFormat/IA16.h"
#include "llvm/MC/MCAssembler.h"
#include "llvm/MC/MCContext.h"
#include "llvm/MC/MCExpr.h"
#include "llvm/MC/MCObjectFileInfo.h"
#include "llvm/MC/MCSectionELF.h"
#include "llvm/MC/MCSymbolELF.h"
#include "llvm/TargetParser/Triple.h"
#include <cassert>

using namespace llvm;

namespace {

static char getIA16SegelfOppositeSuffix(char Suffix) {
  assert((Suffix == '!' || Suffix == '&') &&
         "invalid IA-16 SEGELF suffix");
  return Suffix == '!' ? '&' : '!';
}

static bool isIA16SegelfSectionSymbol(const MCSymbolELF &Symbol) {
  return Symbol.getType() == ELF::STT_SECTION;
}

static SmallString<128> getIA16SegelfAuxSymbolName(const MCSymbolELF &Symbol,
                                                   char Suffix) {
  SmallString<128> AuxName(Symbol.getName());
  if (isIA16SegelfSectionSymbol(Symbol) && !AuxName.empty() &&
      AuxName.back() == '$')
    AuxName.pop_back();

  if (!AuxName.empty()) {
    const char Tail = AuxName.back();
    if (Tail == Suffix)
      return AuxName;
    if (Tail == getIA16SegelfOppositeSuffix(Suffix))
      AuxName.pop_back();
  }
  AuxName.push_back(Suffix);
  return AuxName;
}

static bool isIA16SegelfAuxSymbol(const MCSymbolELF &Symbol) {
  const StringRef Name = Symbol.getName();
  return Name.ends_with("!") || Name.ends_with("&");
}

static bool hasIA16SegelfAuxReference(MCContext &Ctx,
                                      const MCSymbolELF &Symbol) {
  for (char Suffix : StringRef("!&"))
    if (Ctx.lookupSymbol(getIA16SegelfAuxSymbolName(Symbol, Suffix)))
      return true;
  return false;
}

static MCSectionELF &getIA16SegelfAuxSection(MCContext &Ctx,
                                             MCSectionELF &Section,
                                             char Suffix) {
  // GNU IA-16 binutils makes the auxiliary section read-only while retaining
  // the defining section's allocation, code, and group identity.
  // In ELF terms, deliberately do not propagate SHF_WRITE, SHF_MERGE,
  // SHF_STRINGS, or SHF_TLS.
  constexpr unsigned PreservedFlags =
      ELF::SHF_ALLOC | ELF::SHF_EXECINSTR | ELF::SHF_GROUP;
  unsigned Flags = Section.getFlags() & PreservedFlags;
  const unsigned UniqueID = Section.getUniqueID();

  // Record the primary section as the companion's ELF link-order target. This
  // provides an exact association even when several unique input sections
  // share the same name. Non-allocating sections such as .note.GNU-stack are
  // discarded independently and cannot provide a segment origin, so keep
  // their companions free of link-order references. The primary's own
  // link-order dependency is already represented by its section and must not
  // be copied to the companion.
  const MCSymbolELF *LinkedTo = nullptr;
  if ((Section.getFlags() & ELF::SHF_ALLOC) &&
      !(Section.getFlags() & ELF::SHF_MERGE)) {
    Flags |= ELF::SHF_LINK_ORDER;
    LinkedTo = static_cast<const MCSymbolELF *>(Section.getBeginSymbol());
  }

  return *Ctx.getELFSection(
      getIA16SegelfAuxSectionName(Section.getName(), Suffix),
      ELF::SHT_PROGBITS, Flags, /*EntrySize=*/0, Section.getGroup(),
      Section.isComdat(), UniqueID, LinkedTo);
}

static MCSymbolELF *prepareIA16SegelfAuxSymbol(MCStreamer &Streamer,
                                               const MCSymbolELF &Symbol,
                                               char Suffix,
                                               unsigned Binding) {
  MCContext &Ctx = Streamer.getContext();
  auto *AuxSymbol = static_cast<MCSymbolELF *>(Ctx.getOrCreateSymbol(
      getIA16SegelfAuxSymbolName(Symbol, Suffix)));

  // Respect explicit user definitions, including common symbols and aliases.
  // A plain undefined auxiliary created by a prior relocation is completed or
  // rebound below to match its ordinary symbol.
  if (!AuxSymbol->isUndefined() || AuxSymbol->isCommon() ||
      AuxSymbol->isVariable())
    return nullptr;

  MCAssembler *Assembler = Streamer.getAssemblerPtr();
  assert(Assembler && "IA-16 SEGELF auxiliaries require an object streamer");
  Assembler->registerSymbol(*AuxSymbol);

  AuxSymbol->setBinding(Binding);
  AuxSymbol->setVisibility(Symbol.getVisibility());
  AuxSymbol->setOther(Symbol.getOther());
  AuxSymbol->setType(ELF::STT_NOTYPE);
  return AuxSymbol;
}

static void emitIA16SegelfAuxLabel(MCStreamer &Streamer,
                                   const MCSymbolELF &Symbol,
                                   MCSectionELF &Section, char Suffix,
                                   unsigned Binding) {
  MCSymbolELF *AuxSymbol =
      prepareIA16SegelfAuxSymbol(Streamer, Symbol, Suffix, Binding);
  if (!AuxSymbol)
    return;

  MCSectionELF &AuxSection =
      getIA16SegelfAuxSection(Streamer.getContext(), Section, Suffix);

  Streamer.pushSection();
  Streamer.switchSection(&AuxSection);
  Streamer.emitLabel(AuxSymbol);
  Streamer.popSection();
}

static void emitIA16SegelfAbsoluteAux(MCStreamer &Streamer,
                                      const MCSymbolELF &Symbol, char Suffix) {
  MCSymbolELF *AuxSymbol = prepareIA16SegelfAuxSymbol(
      Streamer, Symbol, Suffix, ELF::STB_LOCAL);
  if (!AuxSymbol)
    return;

  Streamer.emitAssignment(
      AuxSymbol, MCConstantExpr::create(0, Streamer.getContext()));
}

static void emitIA16SegelfUndefinedAux(MCStreamer &Streamer,
                                       const MCSymbolELF &Symbol, char Suffix,
                                       unsigned Binding) {
  (void)prepareIA16SegelfAuxSymbol(Streamer, Symbol, Suffix, Binding);
}

static void emitIA16SegelfAuxiliaries(MCStreamer &Streamer,
                                      const MCSymbolELF &Symbol) {
  assert(!isIA16SegelfSectionSymbol(Symbol) &&
         "section symbols use their companion section origins");
  MCContext &Ctx = Streamer.getContext();

  for (char Suffix : StringRef("!&")) {
    if (Symbol.isCommon()) {
      auto *BSS = static_cast<MCSectionELF *>(
          Ctx.getObjectFileInfo()->getBSSSection());
      assert(BSS && "IA-16 ELF requires a BSS section for common symbols");
      // GNU SEGELF maps external common symbols to BSS companion sections and
      // gives their auxiliaries weak binding.
      emitIA16SegelfAuxLabel(Streamer, Symbol, *BSS, Suffix, ELF::STB_WEAK);
      continue;
    }

    if (Symbol.isInSection()) {
      auto &Section = static_cast<MCSectionELF &>(Symbol.getSection());
      emitIA16SegelfAuxLabel(Streamer, Symbol, Section, Suffix,
                            Symbol.getBinding());
      continue;
    }

    if (Symbol.isAbsolute()) {
      if (Symbol.getBinding() == ELF::STB_LOCAL)
        emitIA16SegelfAbsoluteAux(Streamer, Symbol, Suffix);
      else
        // GNU SEGELF leaves global or weak absolute auxiliaries weak and
        // undefined, because no segment base can be derived from an absolute
        // value.
        emitIA16SegelfUndefinedAux(Streamer, Symbol, Suffix, ELF::STB_WEAK);
      continue;
    }

    assert(Symbol.isUndefined() && "unexpected IA-16 SEGELF symbol kind");
    emitIA16SegelfUndefinedAux(Streamer, Symbol, Suffix,
                               Symbol.getBinding() == ELF::STB_WEAK
                                   ? ELF::STB_WEAK
                                   : ELF::STB_GLOBAL);
  }
}

static void emitIA16SegelfSectionAuxiliaries(MCStreamer &Streamer,
                                             MCSymbolELF &Symbol) {
  assert(isIA16SegelfSectionSymbol(Symbol) &&
         "expected an IA-16 ELF section symbol");
  if (!Symbol.isInSection())
    return;

  MCContext &Ctx = Streamer.getContext();
  SmallString<128> Stem(Symbol.getName());
  if (!Stem.empty() && Stem.back() == '$')
    Stem.pop_back();
  if (Stem.empty())
    return;

  // GNU uses foo$ only as a fallback for foo! and foo&.  A real ordinary foo
  // takes precedence even when it remains undefined.
  if (MCSymbol *Ordinary = Ctx.lookupSymbol(Stem))
    if (Ordinary != &Symbol)
      return;

  auto &Section = static_cast<MCSectionELF &>(Symbol.getSection());
  for (char Suffix : StringRef("!&")) {
    const SmallString<128> AuxName =
        getIA16SegelfAuxSymbolName(Symbol, Suffix);
    if (MCSymbol *Existing = Ctx.lookupSymbol(AuxName)) {
      // A plain undefined reference may become the companion section symbol.
      // Respect a real user definition, common, or assignment instead.
      const bool IsThisSectionSymbol =
          Existing->isInSection() &&
          Existing->getSection().getBeginSymbol() == Existing;
      if ((!Existing->isUndefined() && !IsThisSectionSymbol) ||
          Existing->isCommon() || Existing->isVariable())
        continue;
    }

    MCSectionELF &AuxSection = getIA16SegelfAuxSection(Ctx, Section, Suffix);
    Streamer.pushSection();
    Streamer.switchSection(&AuxSection);
    Streamer.popSection();
  }
}

} // end anonymous namespace

void X86TargetStreamer::finish() {
  MCTargetStreamer::finish();

  MCStreamer &Streamer = getStreamer();
  MCContext &Ctx = getContext();
  const Triple &TT = Ctx.getTargetTriple();
  if (!Streamer.isObj() || !Ctx.isELF() || TT.getArch() != Triple::ia16)
    return;

  // Creating the auxiliary symbols mutates MCContext's StringMap.  Snapshot
  // eligible ordinary and section symbols before adding anything to keep
  // iteration valid.  Temporary labels are included only when source or MC
  // lowering has already requested one of their auxiliary names.
  SmallVector<const MCSymbolELF *, 0> Symbols;
  SmallVector<MCSymbolELF *, 0> SectionSymbols;
  for (const auto &Entry : Ctx.getSymbols()) {
    MCSymbol *RawSymbol = Entry.getValue().Symbol;
    if (!RawSymbol)
      continue;

    auto &Symbol = *static_cast<MCSymbolELF *>(RawSymbol);
    const unsigned Type = Symbol.getType();
    if (Symbol.getName().empty() ||
        Symbol.getName() == "_GLOBAL_OFFSET_TABLE_" ||
        isIA16SegelfAuxSymbol(Symbol) || Symbol.isSignature() ||
        Type == ELF::STT_FILE)
      continue;

    if (isIA16SegelfSectionSymbol(Symbol)) {
      if (Symbol.isInSection())
        SectionSymbols.push_back(&Symbol);
      continue;
    }

    if (RawSymbol->isTemporary() &&
        (!Symbol.isInSection() ||
         !hasIA16SegelfAuxReference(Ctx, Symbol)))
      continue;

    Symbols.push_back(&Symbol);
  }

  // Codegen's named temporary labels are registered with the assembler, but
  // do not necessarily have a symbol entry that lookup by name can find.
  for (const MCSymbol &Raw : Streamer.getAssemblerPtr()->symbols()) {
    const auto &Symbol = static_cast<const MCSymbolELF &>(Raw);
    if (Symbol.isInSection() && !Symbol.getName().empty() &&
        !isIA16SegelfAuxSymbol(Symbol) && !isIA16SegelfSectionSymbol(Symbol) &&
        Ctx.lookupSymbol(Symbol.getName()) != &Symbol &&
        hasIA16SegelfAuxReference(Ctx, Symbol))
      Symbols.push_back(&Symbol);
  }

  // Ordinary symbols take precedence over the foo$ section-symbol fallback.
  for (const MCSymbolELF *Symbol : Symbols)
    emitIA16SegelfAuxiliaries(Streamer, *Symbol);
  for (MCSymbolELF *Symbol : SectionSymbols)
    emitIA16SegelfSectionAuxiliaries(Streamer, *Symbol);
}
