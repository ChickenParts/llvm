//===-- OMFDump.cpp - OMF-specific dumper -----------------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
///
/// \file
/// This file implements the OMF-specific dumper for llvm-objdump.
///
//===----------------------------------------------------------------------===//

#include "llvm-objdump.h"
#include "llvm/Object/OMF.h"
#include "llvm/Object/OMFObjectFileAdapter.h"
#include "llvm/Support/Format.h"
#include "llvm/Support/raw_ostream.h"
#include <climits>

using namespace llvm;
using namespace llvm::object;

namespace {
class OMFDumper : public objdump::Dumper {
  const OMFObjectFileAdapter &Obj;

public:
  OMFDumper(const OMFObjectFileAdapter &O) : Dumper(O), Obj(O) {}
  void printPrivateHeaders() override;
};
} // namespace

static StringRef lookupLName(ArrayRef<std::string> LNames, uint16_t Idx) {
  if (Idx < LNames.size())
    return LNames[Idx];
  return "<invalid>";
}

static const char *alignName(uint8_t A) {
  switch (A) {
  case 0: return "absolute";
  case 1: return "byte";
  case 2: return "word";
  case 3: return "para";
  case 4: return "page";
  case 5: return "dword";
  default: return "?";
  }
}

static const char *combinationName(uint8_t C) {
  switch (C) {
  case 0: return "private";
  case 2: return "public";
  case 4: return "stack";
  case 5: return "common";
  case 6: return "public";
  case 7: return "public";
  default: return "?";
  }
}

void OMFDumper::printPrivateHeaders() {
  const omf::OMFObjectFile &OMF = Obj.getOMF();
  auto LNames = OMF.getLNames();
  auto Segs = OMF.getSegdefs();
  auto Groups = OMF.getGrpdefs();
  auto Pubs = OMF.getPubdefs();
  auto Exts = OMF.getExtdefs();
  auto Ledatas = OMF.getLedataRecords();
  auto Fixups = OMF.getFixups();

  OS << "\nModule name: " << OMF.getModuleName() << "\n";

  if (!LNames.empty()) {
    OS << "\nLNAMES (" << LNames.size() - 1 << "):\n";
    for (size_t I = 1; I < LNames.size(); ++I)
      OS << format("  [%3zu] ", I) << LNames[I] << "\n";
  }

  if (Segs.size() > 1) {
    OS << "\nSEGDEFs (" << Segs.size() - 1 << "):\n";
    for (size_t I = 1; I < Segs.size(); ++I) {
      const auto &S = Segs[I];
      OS << format("  [%3zu] ", I) << lookupLName(LNames, S.nameIndex)
         << " class=" << lookupLName(LNames, S.classIndex)
         << format(" length=0x%x", S.length)
         << " align=" << alignName(S.alignment)
         << " comb=" << combinationName(S.combination)
         << " use" << (S.use32 ? "32" : "16")
         << (S.big ? " big" : "") << "\n";
    }
  }

  if (Groups.size() > 1) {
    OS << "\nGRPDEFs (" << Groups.size() - 1 << "):\n";
    for (size_t I = 1; I < Groups.size(); ++I) {
      const auto &G = Groups[I];
      OS << format("  [%3zu] ", I) << lookupLName(LNames, G.nameIndex) << " {";
      for (size_t J = 0; J < G.segIndices.size(); ++J) {
        if (J)
          OS << ", ";
        uint16_t SI = G.segIndices[J];
        if (SI < Segs.size())
          OS << lookupLName(LNames, Segs[SI].nameIndex);
        else
          OS << "#" << SI;
      }
      OS << "}\n";
    }
  }

  if (!Pubs.empty()) {
    OS << "\nPUBDEFs (" << Pubs.size() << "):\n";
    for (const auto &P : Pubs) {
      StringRef SegName = (P.segIndex && P.segIndex < Segs.size())
                              ? lookupLName(LNames, Segs[P.segIndex].nameIndex)
                              : StringRef(P.segIndex == 0 ? "<absolute>" : "?");
      OS << format("  %08x ", P.offset) << SegName << ":" << P.name << "\n";
    }
  }

  if (!Exts.empty()) {
    OS << "\nEXTDEFs (" << Exts.size() << "):\n";
    for (size_t I = 0; I < Exts.size(); ++I)
      OS << format("  [%3zu] ", I + 1) << Exts[I].name << "\n";
  }

  if (!Ledatas.empty())
    OS << "\nLEDATA records: " << Ledatas.size() << "\n";
  if (!Fixups.empty())
    OS << "FIXUPP records: " << Fixups.size() << "\n";
}

std::unique_ptr<objdump::Dumper>
objdump::createOMFDumper(const object::OMFObjectFileAdapter &Obj) {
  return std::make_unique<OMFDumper>(Obj);
}

Error objdump::getOMFRelocationValueString(const OMFObjectFileAdapter *Obj,
                                           const RelocationRef &RelRef,
                                           SmallVectorImpl<char> &Result) {
  const omf::OMFObjectFile &OMF = Obj->getOMF();
  auto Fixups = OMF.getFixups();
  auto Segs = OMF.getSegdefs();
  auto Groups = OMF.getGrpdefs();
  auto Exts = OMF.getExtdefs();
  auto LNames = OMF.getLNames();

  // DataRefImpl encoding from the adapter: d.a = section index (0-based),
  // d.b = local fixup ordinal within that section.
  DataRefImpl Rel = RelRef.getRawDataRefImpl();
  uint32_t SecIdx = Rel.d.a;
  uint32_t FixOrd = Rel.d.b;

  // Walk fixups to find the one at (SecIdx, FixOrd). We can't call
  // SectionFixups directly from here without re-exposing it, so find the
  // FixOrd-th fixup whose LEDATA segment matches SecIdx+1.
  auto Ledatas = OMF.getLedataRecords();
  size_t Found = SIZE_MAX;
  uint32_t Seen = 0;
  for (size_t I = 0; I < Fixups.size(); ++I) {
    const auto &F = Fixups[I];
    if (F.ledataIndex >= Ledatas.size())
      continue;
    uint16_t S = Ledatas[F.ledataIndex].segIndex;
    if (S == 0 || S - 1u != SecIdx)
      continue;
    if (Seen == FixOrd) {
      Found = I;
      break;
    }
    ++Seen;
  }
  if (Found == SIZE_MAX) {
    Result.append({'?'});
    return Error::success();
  }
  const auto &F = Fixups[Found];

  std::string Buf;
  raw_string_ostream OS(Buf);
  uint8_t Method = F.fixMethod & 0x03;
  if (Method == 0) {
    if (F.targetIndex > 0 && F.targetIndex < Segs.size()) {
      uint16_t NameIdx = Segs[F.targetIndex].nameIndex;
      if (NameIdx < LNames.size())
        OS << LNames[NameIdx];
    } else {
      OS << "SEG#" << F.targetIndex;
    }
  } else if (Method == 1) {
    if (F.targetIndex > 0 && F.targetIndex < Groups.size()) {
      uint16_t NameIdx = Groups[F.targetIndex].nameIndex;
      if (NameIdx < LNames.size())
        OS << LNames[NameIdx];
    } else {
      OS << "GRP#" << F.targetIndex;
    }
  } else if (Method == 2) {
    uint32_t Idx = F.targetIndex; // 1-based
    if (Idx > 0 && Idx - 1 < Exts.size())
      OS << Exts[Idx - 1].name;
    else
      OS << "EXT#" << F.targetIndex;
  } else {
    OS << "FRAME#" << F.targetIndex;
  }
  if (F.displacement)
    OS << "+0x" << format_hex_no_prefix(static_cast<uint32_t>(F.displacement), 0);
  StringRef S(Buf);
  Result.append(S.begin(), S.end());
  return Error::success();
}
