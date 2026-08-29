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
#include "llvm/MC/MCContext.h"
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

static SmallString<128> getIA16SegelfAuxSymbolName(StringRef Name,
                                                   char Suffix) {
  SmallString<128> AuxName(Name);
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

static SmallString<128> getIA16SegelfAuxSectionName(StringRef Name,
                                                    char Suffix) {
  SmallString<128> AuxName(Name);
  if (!AuxName.empty()) {
    const char Tail = AuxName.back();
    if (Tail == Suffix)
      return AuxName;
    if (Tail == '$' || Tail == getIA16SegelfOppositeSuffix(Suffix))
      AuxName.pop_back();
  }
  AuxName.push_back(Suffix);
  return AuxName;
}

static bool isIA16SegelfAuxSymbol(const MCSymbolELF &Symbol) {
  const StringRef Name = Symbol.getName();
  return Name.ends_with("!") || Name.ends_with("&");
}

static MCSectionELF &getIA16SegelfAuxSection(MCContext &Ctx,
                                             MCSectionELF &Section,
                                             char Suffix) {
  // GNU IA-16 binutils makes the auxiliary section read-only while retaining
  // the defining section's allocation, code, group, and link-order identity.
  // In ELF terms, deliberately do not propagate SHF_WRITE, SHF_MERGE,
  // SHF_STRINGS, or SHF_TLS.
  constexpr unsigned PreservedFlags =
      ELF::SHF_ALLOC | ELF::SHF_EXECINSTR | ELF::SHF_GROUP |
      ELF::SHF_LINK_ORDER;
  const unsigned Flags = Section.getFlags() & PreservedFlags;
  const unsigned UniqueID = Section.getUniqueID();
  const auto *LinkedTo =
      static_cast<const MCSymbolELF *>(Section.getLinkedToSymbol());

  return *Ctx.getELFSection(
      getIA16SegelfAuxSectionName(Section.getName(), Suffix),
      ELF::SHT_PROGBITS, Flags, /*EntrySize=*/0, Section.getGroup(),
      Section.isComdat(), UniqueID, LinkedTo);
}

static void emitIA16SegelfAuxSymbol(MCStreamer &Streamer,
                                    MCSymbolELF &Symbol, char Suffix) {
  MCContext &Ctx = Streamer.getContext();
  auto *AuxSymbol = static_cast<MCSymbolELF *>(Ctx.getOrCreateSymbol(
      getIA16SegelfAuxSymbolName(Symbol.getName(), Suffix)));

  // Respect an explicit user definition.  An undefined symbol introduced by a
  // relocation is completed here when its ordinary definition is present in
  // this object.
  if (!AuxSymbol->isUndefined())
    return;

  AuxSymbol->setBinding(Symbol.getBinding());
  AuxSymbol->setVisibility(Symbol.getVisibility());
  AuxSymbol->setOther(Symbol.getOther());
  AuxSymbol->setType(ELF::STT_NOTYPE);

  auto &Section = static_cast<MCSectionELF &>(Symbol.getSection());
  MCSectionELF &AuxSection = getIA16SegelfAuxSection(Ctx, Section, Suffix);

  Streamer.pushSection();
  Streamer.switchSection(&AuxSection);
  Streamer.emitLabel(AuxSymbol);
  Streamer.popSection();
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
  // the eligible definitions before adding anything to keep iteration valid.
  SmallVector<MCSymbolELF *, 0> Definitions;
  for (const auto &Entry : Ctx.getSymbols()) {
    MCSymbol *RawSymbol = Entry.getValue().Symbol;
    if (!RawSymbol || RawSymbol->isTemporary() || !RawSymbol->isInSection())
      continue;

    auto &Symbol = *static_cast<MCSymbolELF *>(RawSymbol);
    const unsigned Type = Symbol.getType();
    if (Symbol.getName().empty() ||
        Symbol.getName() == "_GLOBAL_OFFSET_TABLE_" ||
        isIA16SegelfAuxSymbol(Symbol) || Symbol.isSignature() ||
        Type == ELF::STT_SECTION || Type == ELF::STT_FILE)
      continue;

    Definitions.push_back(&Symbol);
  }

  for (MCSymbolELF *Symbol : Definitions) {
    emitIA16SegelfAuxSymbol(Streamer, *Symbol, '!');
    emitIA16SegelfAuxSymbol(Streamer, *Symbol, '&');
  }
}
