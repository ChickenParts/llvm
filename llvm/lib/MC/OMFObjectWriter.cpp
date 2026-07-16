//===- lib/MC/OMFObjectWriter.cpp - OMF Object File Writer ---------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// MC-level writer that translates MCAssembler state into Intel/Microsoft OMF
// records and emits a .obj file.  The byte-level OMF encoding is provided by
// llvm::object::omf::OMFWriter; this translator's job is to iterate MC
// sections/symbols/fixups and feed them to the OMF writer.
//
// Supported fixup handling is target-specific: the paired
// MCOMFObjectTargetWriter maps each MC fixup kind to an OMF location type.
//
//===----------------------------------------------------------------------===//

#include "llvm/MC/MCOMFObjectWriter.h"
#include "llvm/ADT/DenseMap.h"
#include "llvm/ADT/DenseSet.h"
#include "llvm/ADT/SmallString.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/MC/MCAsmBackend.h"
#include "llvm/MC/MCAssembler.h"
#include "llvm/MC/MCContext.h"
#include "llvm/MC/MCFixup.h"
#include "llvm/MC/MCSection.h"
#include "llvm/MC/MCSymbol.h"
#include "llvm/MC/MCValue.h"
#include "llvm/MC/OMFWriter.h"
#include <memory>
#include <string>

using namespace llvm;
using namespace llvm::object;

namespace {
class OMFObjectWriterImpl final : public OMFObjectWriter {
  std::unique_ptr<MCOMFObjectTargetWriter> TargetWriter;
  raw_pwrite_stream &OS;
  DenseSet<const MCSymbol *> Globals;

  struct PendingFixup {
    const MCFragment *Fragment;
    uint32_t FragmentOffset;
    uint8_t LocationType;
    bool SelfRelative;
    const MCSymbol *Target; // symbol (or null for section-relative)
    int32_t Addend;
  };
  SmallVector<PendingFixup, 16> Fixups;

public:
  OMFObjectWriterImpl(std::unique_ptr<MCOMFObjectTargetWriter> MOTW,
                      raw_pwrite_stream &OutS)
      : TargetWriter(std::move(MOTW)), OS(OutS) {}

  void markGlobal(const MCSymbol *Sym) override { Globals.insert(Sym); }

  void recordRelocation(const MCFragment &F, const MCFixup &Fixup,
                        MCValue Target, uint64_t &FixedValue) override;

  uint64_t writeObject() override;

private:
  /// Classify a section name into an OMF class string.
  static StringRef classForSection(const MCSection &Sec) {
    if (Sec.isText())
      return "CODE";
    if (Sec.isBssSection())
      return "BSS";
    StringRef Name = Sec.getName();
    if (Name.starts_with(".rodata") || Name == "CONST")
      return "CONST";
    return "DATA";
  }

  /// Map MC alignment to OMF alignment code.
  static uint8_t alignToSegAttr(Align A) {
    uint64_t V = A.value();
    if (V <= 1)
      return omf::SEGATTR_BYTE;
    if (V <= 2)
      return omf::SEGATTR_WORD;
    if (V <= 4)
      return omf::SEGATTR_DWORD;
    if (V <= 16)
      return omf::SEGATTR_PARA;
    return omf::SEGATTR_PAGE;
  }
};
} // namespace

void OMFObjectWriterImpl::recordRelocation(const MCFragment &F,
                                           const MCFixup &Fixup, MCValue Target,
                                           uint64_t &FixedValue) {
  uint8_t LocType = 0;
  bool SelfRel = false;
  if (!TargetWriter->translateFixup(Fixup, LocType, SelfRel)) {
    Asm->reportError(Fixup.getLoc(),
                     "unsupported fixup for OMF object output");
    return;
  }

  const MCSymbol *Sym = nullptr;
  if (const auto *SA = Target.getAddSym())
    Sym = SA;

  PendingFixup PF;
  PF.Fragment = &F;
  PF.FragmentOffset = Fixup.getOffset();
  PF.LocationType = LocType;
  PF.SelfRelative = SelfRel;
  PF.Target = Sym;
  PF.Addend = static_cast<int32_t>(Target.getConstant());

  // MC's PC-relative addend convention bakes in `-size_of_field` so that
  // `final_bytes = (S - location) + addend = S - location - size`, which
  // is what the CPU expects (next_pc + disp = location + size + disp = S).
  //
  // The OMF FIXUPP spec puts that `-size` term implicitly inside the
  // linker's resolution math: `final_bytes = (S + Displacement) - (location
  // + size)`. So a plain extern call needs Displacement=0 here, not -2.
  // Strip the MC-framework adjustment by adding back the field size for
  // self-relative fixups.
  if (SelfRel) {
    unsigned FieldSize = 0;
    switch (LocType) {
    case 0: // lobyte
    case 4: // hibyte
      FieldSize = 1;
      break;
    case 1: // 16-bit offset
    case 2: // 16-bit base/seg selector
      FieldSize = 2;
      break;
    case 3: // 16:16 far pointer
      FieldSize = 4;
      break;
    case 5: // 32-bit offset
      FieldSize = 4;
      break;
    }
    PF.Addend += static_cast<int32_t>(FieldSize);
  }

  Fixups.push_back(PF);

  // The fixup's displacement is emitted inside the LEDATA data; the linker
  // will adjust it.  Zero out the patched bytes so we don't leak whatever
  // the code emitter put there before the actual displacement is known.
  FixedValue = 0;
}

uint64_t OMFObjectWriterImpl::writeObject() {
  omf::OMFWriter W;

  // Module name from the MC context's main file name when available.
  StringRef Main = Asm->getContext().getMainFileName();
  W.setModuleName(Main.empty() ? "out.obj" : Main);

  // Assign each MC section an OMF segment index.  Also collect its bytes.
  DenseMap<const MCSection *, unsigned> SecToSeg;
  SmallVector<SmallVector<char, 64>, 4> SectionBuffers;

  for (MCSection &Sec : *Asm) {
    uint64_t Size = Asm->getSectionAddressSize(Sec);
    if (Size == 0)
      continue;

    if (Size > 0x10000) {
      Asm->getContext().reportError({},
          "OMF segment exceeds the 64KB 16-bit segment limit");
      continue;
    }

    StringRef Name = Sec.getName();
    unsigned Idx;
    if (Sec.isBssSection()) {
      Idx = W.addUninitializedSegment(Name, classForSection(Sec), Size,
                                      alignToSegAttr(Sec.getAlign()),
                                      omf::SEGCOMB_PUBLIC);
    } else {
      SectionBuffers.emplace_back();
      auto &Buf = SectionBuffers.back();
      raw_svector_ostream VecOS(Buf);
      Asm->writeSectionData(VecOS, &Sec);
      ArrayRef<uint8_t> Data(reinterpret_cast<const uint8_t *>(Buf.data()),
                             Buf.size());
      Idx = W.addSegment(Name, classForSection(Sec), Data,
                         alignToSegAttr(Sec.getAlign()),
                         omf::SEGCOMB_PUBLIC);
    }
    SecToSeg[&Sec] = Idx;
  }

  // Walk symbols: defined globals become PUBDEFs, undefined referenced
  // symbols become EXTDEFs.  We also remember each external symbol's index
  // so we can resolve fixup targets below.
  DenseMap<const MCSymbol *, unsigned> ExtIndex;

  for (const MCSymbol &Sym : Asm->symbols()) {
    if (Sym.isTemporary())
      continue;
    if (Sym.isUndefined()) {
      // Only emit EXTDEF for symbols actually used by a fixup.  We scan
      // fixups after sections so we know which undefined symbols are
      // referenced; do a two-pass here.
      continue;
    }
    // Only emit PUBDEF for symbols explicitly flagged .globl / .weak.
    if (!Globals.count(&Sym) && !Sym.isCommon())
      continue;

    const MCSection &Sec = Sym.getSection();
    auto It = SecToSeg.find(&Sec);
    if (It == SecToSeg.end())
      continue;
    uint64_t Off = Asm->getSymbolOffset(Sym);
    if (Off > UINT16_MAX) {
      Asm->getContext().reportError({},
          "OMF public symbol offset exceeds 16 bits");
      continue;
    }
    W.addPublicSymbol(Sym.getName(), It->second, static_cast<uint16_t>(Off));
  }

  // First pass over fixups: register any undefined-symbol references as
  // externals so we know their 1-based index.
  for (const auto &PF : Fixups) {
    if (PF.Target && PF.Target->isUndefined()) {
      if (!ExtIndex.count(PF.Target)) {
        unsigned Idx = W.addExternalSymbol(PF.Target->getName());
        ExtIndex[PF.Target] = Idx;
      }
    }
  }

  // Second pass: emit a WriterFixup for each pending relocation.
  for (const auto &PF : Fixups) {
    const MCSection *SrcSec = PF.Fragment->getParent();
    auto SegIt = SecToSeg.find(SrcSec);
    if (SegIt == SecToSeg.end())
      continue;
    uint64_t FragOff = Asm->getFragmentOffset(*PF.Fragment);
    uint64_t DataOff = FragOff + PF.FragmentOffset;
    if (DataOff > UINT16_MAX) {
      Asm->getContext().reportError({},
          "OMF fixup offset exceeds 16 bits");
      continue;
    }
    omf::WriterFixup WF;
    WF.segIndex = SegIt->second;
    WF.dataOffset = static_cast<uint16_t>(DataOff);
    WF.locationType = PF.LocationType;
    WF.selfRelative = PF.SelfRelative;

    int64_t Displacement = PF.Addend;
    if (PF.Target && PF.Target->isUndefined()) {
      WF.targetMethod = omf::FIXTGT_EXTIDX;
      WF.targetIndex = ExtIndex.lookup(PF.Target);
    } else if (PF.Target && PF.Target->isDefined()) {
      // Target resolves to a segment within this object. Use the target
      // symbol's containing segment and retain the full offset until checked.
      auto It = SecToSeg.find(&PF.Target->getSection());
      if (It == SecToSeg.end())
        continue;
      WF.targetMethod = omf::FIXTGT_SEGIDX;
      WF.targetIndex = It->second;
      Displacement +=
          static_cast<int64_t>(Asm->getSymbolOffset(*PF.Target));
    } else {
      // Section-relative fixup: target is the source segment.
      WF.targetMethod = omf::FIXTGT_SEGIDX;
      WF.targetIndex = SegIt->second;
    }

    if (Displacement < -32768 || Displacement > 65535) {
      Asm->getContext().reportError({},
          "OMF fixup displacement exceeds the 16-bit field");
      continue;
    }
    WF.displacement = static_cast<int32_t>(Displacement);
    W.addFixup(WF);
  }

  // Write to a scratch buffer, then to the output stream.
  SmallVector<char, 256> Buffer;
  raw_svector_ostream VecOS(Buffer);
  if (auto E = W.write(VecOS)) {
    Asm->getContext().reportError({}, toString(std::move(E)));
    return 0;
  }
  OS.write(Buffer.data(), Buffer.size());
  return Buffer.size();
}

std::unique_ptr<MCObjectWriter>
llvm::createOMFObjectWriter(std::unique_ptr<MCOMFObjectTargetWriter> MOTW,
                            raw_pwrite_stream &OS) {
  return std::make_unique<OMFObjectWriterImpl>(std::move(MOTW), OS);
}
