//===- OMFObjectFileAdapter.cpp - OMF as ObjectFile -----------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "llvm/Object/OMFObjectFileAdapter.h"
#include "llvm/ADT/StringRef.h"
#include "llvm/ADT/Twine.h"
#include "llvm/Object/Error.h"
#include "llvm/TargetParser/SubtargetFeature.h"
#include <algorithm>
#include <limits>

using namespace llvm;
using namespace llvm::object;

static uint64_t decodeOMFAlignment(uint8_t Align) {
  switch (Align) {
  case 0:
  case 1:
    return 1;
  case 2:
    return 2;
  case 3:
    return 16;
  case 4:
    return 256;
  case 5:
    return 4;
  case 6:
    return 4096;
  default:
    return 1;
  }
}

OMFObjectFileAdapter::OMFObjectFileAdapter(
    MemoryBufferRef Object, std::unique_ptr<omf::OMFObjectFile> OMFObj)
    : ObjectFile(Binary::ID_OMF, Object), OMF(std::move(OMFObj)) {
  for (const auto &Seg : OMF->getSegdefs())
    Has32BitSegments |= Seg.use32;

  NumSymbols = OMF->getPubdefs().size() +
               (OMF->getComdats().empty() ? 0 : OMF->getComdats().size() - 1) +
               OMF->getExtdefs().size() + OMF->getAliases().size();
  buildSectionData();
  buildFixupMap();
}

Expected<std::unique_ptr<OMFObjectFileAdapter>>
OMFObjectFileAdapter::create(MemoryBufferRef Object) {
  auto OMFOrErr = omf::OMFObjectFile::create(Object);
  if (!OMFOrErr)
    return OMFOrErr.takeError();

  const omf::OMFObjectFile &Parsed = **OMFOrErr;
  auto Segs = Parsed.getSegdefs();
  auto Comdats = Parsed.getComdats();
  constexpr uint64_t MaxMaterializedSection = uint64_t(256) << 20;
  for (const auto &LD : Parsed.getLedataRecords()) {
    uint64_t End = uint64_t(LD.offset) + LD.data.size();
    if (End > MaxMaterializedSection)
      return make_error<StringError>(
          "OMF initialized section extent exceeds 256 MiB safety limit",
          inconvertibleErrorCode());
    if (LD.comdatIndex) {
      if (LD.comdatIndex >= Comdats.size())
        return make_error<StringError>("OMF data references invalid COMDAT",
                                       inconvertibleErrorCode());
    } else {
      if (LD.segIndex == 0 || LD.segIndex >= Segs.size())
        return make_error<StringError>("OMF data references invalid SEGDEF",
                                       inconvertibleErrorCode());
      if (End > Segs[LD.segIndex].length)
        return make_error<StringError>(
            "OMF data extends beyond its SEGDEF length",
            inconvertibleErrorCode());
    }
  }

  return std::unique_ptr<OMFObjectFileAdapter>(
      new OMFObjectFileAdapter(Object, std::move(*OMFOrErr)));
}

void OMFObjectFileAdapter::buildSectionData() {
  auto Segdefs = OMF->getSegdefs();
  auto LNames = OMF->getLNames();
  NumSegmentSections = Segdefs.empty() ? 0 : Segdefs.size() - 1;
  SectionsData.reserve(NumSegmentSections +
                       (OMF->getComdats().empty()
                            ? 0
                            : OMF->getComdats().size() - 1));

  for (size_t I = 1; I < Segdefs.size(); ++I) {
    const auto &Seg = Segdefs[I];
    SectionData S;
    S.OMFIndex = I;
    S.Size = Seg.length;
    S.Alignment = decodeOMFAlignment(Seg.alignment);
    if (Seg.nameIndex < LNames.size())
      S.Name = LNames[Seg.nameIndex];
    if (S.Name.empty())
      S.Name = (Twine(".omf.seg.") + Twine(I)).str();

    StringRef Class =
        Seg.classIndex < LNames.size() ? StringRef(LNames[Seg.classIndex])
                                      : StringRef();
    if (Class.equals_insensitive("CODE") ||
        StringRef(S.Name).contains_insensitive("TEXT"))
      S.Kind = SectionKind::Text;
    else if (Class.equals_insensitive("BSS") ||
             StringRef(S.Name).contains_insensitive("BSS"))
      S.Kind = SectionKind::BSS;
    else if (Class.equals_insensitive("DATA") ||
             Class.equals_insensitive("CONST") ||
             StringRef(S.Name).contains_insensitive("DATA"))
      S.Kind = SectionKind::Data;
    SectionsData.push_back(std::move(S));
  }

  auto Comdats = OMF->getComdats();
  for (size_t I = 1; I < Comdats.size(); ++I) {
    const auto &C = Comdats[I];
    SectionData S;
    S.IsComdat = true;
    S.OMFIndex = I;
    S.Alignment = decodeOMFAlignment(C.alignment);
    if (C.publicNameIndex < LNames.size())
      S.Name = LNames[C.publicNameIndex];
    if (S.Name.empty())
      S.Name = (Twine(".omf.comdat.") + Twine(I)).str();

    unsigned Allocation = C.attributes & 0x0f;
    if (Allocation == 1 || Allocation == 3)
      S.Kind = SectionKind::Text;
    else if (Allocation == 2 || Allocation == 4)
      S.Kind = SectionKind::Data;
    else if (C.baseSegmentIndex && C.baseSegmentIndex <= NumSegmentSections)
      S.Kind = SectionsData[C.baseSegmentIndex - 1].Kind;
    SectionsData.push_back(std::move(S));
  }

  auto Records = OMF->getLedataRecords();
  DataRecordSections.assign(Records.size(), std::numeric_limits<uint32_t>::max());
  for (size_t RI = 0; RI < Records.size(); ++RI) {
    const auto &LD = Records[RI];
    uint32_t SectionIndex;
    if (LD.comdatIndex)
      SectionIndex =
          static_cast<uint32_t>(NumSegmentSections + LD.comdatIndex - 1);
    else
      SectionIndex = LD.segIndex - 1;
    if (SectionIndex >= SectionsData.size())
      continue;
    DataRecordSections[RI] = SectionIndex;

    SectionData &S = SectionsData[SectionIndex];
    size_t End = static_cast<size_t>(LD.offset) + LD.data.size();
    S.Size = std::max<uint64_t>(S.Size, End);
    if (End > S.Data.size())
      S.Data.resize(End, 0);
    std::copy(LD.data.begin(), LD.data.end(), S.Data.begin() + LD.offset);
  }

  constexpr uint64_t MaxMaterializedSection = uint64_t(256) << 20;
  for (SectionData &S : SectionsData)
    if (S.Kind != SectionKind::BSS && S.Size <= MaxMaterializedSection &&
        S.Data.size() < S.Size)
      S.Data.resize(static_cast<size_t>(S.Size), 0);
}

void OMFObjectFileAdapter::buildFixupMap() {
  SectionFixups.resize(SectionsData.size());
  auto Fixups = OMF->getFixups();
  for (size_t I = 0; I < Fixups.size(); ++I) {
    const auto &Fix = Fixups[I];
    if (Fix.ledataIndex >= DataRecordSections.size())
      continue;
    uint32_t SectionIndex = DataRecordSections[Fix.ledataIndex];
    if (SectionIndex < SectionFixups.size())
      SectionFixups[SectionIndex].push_back(I);
  }
}

uint8_t OMFObjectFileAdapter::getBytesInAddress() const {
  return Has32BitSegments ? 4 : 2;
}

StringRef OMFObjectFileAdapter::getFileFormatName() const {
  return Has32BitSegments ? "OMF-i386" : "OMF-i86";
}

Triple::ArchType OMFObjectFileAdapter::getArch() const {
  return Has32BitSegments ? Triple::x86 : Triple::ia16;
}

Expected<SubtargetFeatures> OMFObjectFileAdapter::getFeatures() const {
  return SubtargetFeatures();
}

void OMFObjectFileAdapter::moveSectionNext(DataRefImpl &Sec) const {
  ++Sec.d.a;
}

section_iterator OMFObjectFileAdapter::section_begin() const {
  DataRefImpl DRI;
  DRI.d.a = 0;
  return section_iterator(SectionRef(DRI, this));
}

section_iterator OMFObjectFileAdapter::section_end() const {
  DataRefImpl DRI;
  DRI.d.a = static_cast<uint32_t>(SectionsData.size());
  return section_iterator(SectionRef(DRI, this));
}

Expected<StringRef>
OMFObjectFileAdapter::getSectionName(DataRefImpl Sec) const {
  if (Sec.d.a >= SectionsData.size())
    return errorCodeToError(object_error::invalid_section_index);
  return StringRef(SectionsData[Sec.d.a].Name);
}

uint64_t OMFObjectFileAdapter::getSectionAddress(DataRefImpl Sec) const {
  return 0;
}

uint64_t OMFObjectFileAdapter::getSectionIndex(DataRefImpl Sec) const {
  return Sec.d.a;
}

uint64_t OMFObjectFileAdapter::getSectionSize(DataRefImpl Sec) const {
  return Sec.d.a < SectionsData.size() ? SectionsData[Sec.d.a].Size : 0;
}

Expected<ArrayRef<uint8_t>>
OMFObjectFileAdapter::getSectionContents(DataRefImpl Sec) const {
  if (Sec.d.a >= SectionsData.size())
    return errorCodeToError(object_error::invalid_section_index);
  const auto &D = SectionsData[Sec.d.a].Data;
  return ArrayRef<uint8_t>(D.data(), D.size());
}

uint64_t OMFObjectFileAdapter::getSectionAlignment(DataRefImpl Sec) const {
  return Sec.d.a < SectionsData.size() ? SectionsData[Sec.d.a].Alignment : 1;
}

bool OMFObjectFileAdapter::isSectionCompressed(DataRefImpl Sec) const {
  return false;
}

bool OMFObjectFileAdapter::isSectionText(DataRefImpl Sec) const {
  return Sec.d.a < SectionsData.size() &&
         SectionsData[Sec.d.a].Kind == SectionKind::Text;
}

bool OMFObjectFileAdapter::isSectionData(DataRefImpl Sec) const {
  return Sec.d.a < SectionsData.size() &&
         SectionsData[Sec.d.a].Kind == SectionKind::Data;
}

bool OMFObjectFileAdapter::isSectionBSS(DataRefImpl Sec) const {
  return Sec.d.a < SectionsData.size() &&
         SectionsData[Sec.d.a].Kind == SectionKind::BSS;
}

bool OMFObjectFileAdapter::isSectionVirtual(DataRefImpl Sec) const {
  return isSectionBSS(Sec);
}

void OMFObjectFileAdapter::moveSymbolNext(DataRefImpl &Symb) const {
  ++Symb.d.a;
}

basic_symbol_iterator OMFObjectFileAdapter::symbol_begin() const {
  DataRefImpl DRI;
  DRI.d.a = 0;
  return basic_symbol_iterator(SymbolRef(DRI, this));
}

basic_symbol_iterator OMFObjectFileAdapter::symbol_end() const {
  DataRefImpl DRI;
  DRI.d.a = static_cast<uint32_t>(NumSymbols);
  return basic_symbol_iterator(SymbolRef(DRI, this));
}

Expected<StringRef>
OMFObjectFileAdapter::getSymbolName(DataRefImpl Symb) const {
  size_t Index = Symb.d.a;
  auto Pubs = OMF->getPubdefs();
  auto Comdats = OMF->getComdats();
  auto Exts = OMF->getExtdefs();
  auto Aliases = OMF->getAliases();
  size_t NumComdats = Comdats.empty() ? 0 : Comdats.size() - 1;

  if (Index < Pubs.size())
    return StringRef(Pubs[Index].name);
  Index -= Pubs.size();
  if (Index < NumComdats) {
    uint16_t NameIndex = Comdats[Index + 1].publicNameIndex;
    auto LNames = OMF->getLNames();
    return NameIndex < LNames.size() ? StringRef(LNames[NameIndex])
                                    : StringRef();
  }
  Index -= NumComdats;
  if (Index < Exts.size())
    return StringRef(Exts[Index].name);
  Index -= Exts.size();
  if (Index < Aliases.size())
    return StringRef(Aliases[Index].alias);
  return errorCodeToError(object_error::invalid_symbol_index);
}

Expected<uint64_t>
OMFObjectFileAdapter::getSymbolAddress(DataRefImpl Symb) const {
  size_t Index = Symb.d.a;
  auto Pubs = OMF->getPubdefs();
  if (Index < Pubs.size())
    return Pubs[Index].offset;
  Index -= Pubs.size();
  size_t NumComdats =
      OMF->getComdats().empty() ? 0 : OMF->getComdats().size() - 1;
  if (Index < NumComdats)
    return OMF->getComdats()[Index + 1].offset;
  return 0;
}

uint64_t OMFObjectFileAdapter::getSymbolValueImpl(DataRefImpl Symb) const {
  size_t Index = Symb.d.a;
  auto Pubs = OMF->getPubdefs();
  if (Index < Pubs.size())
    return Pubs[Index].offset;
  Index -= Pubs.size();
  size_t NumComdat =
      OMF->getComdats().empty() ? 0 : OMF->getComdats().size() - 1;
  if (Index < NumComdat)
    return OMF->getComdats()[Index + 1].offset;
  return 0;
}

uint64_t
OMFObjectFileAdapter::getCommonSymbolSizeImpl(DataRefImpl Symb) const {
  size_t Index = Symb.d.a;
  size_t NumPub = OMF->getPubdefs().size();
  size_t NumComdat =
      OMF->getComdats().empty() ? 0 : OMF->getComdats().size() - 1;
  if (Index < NumPub + NumComdat)
    return 0;
  Index -= NumPub + NumComdat;
  auto Exts = OMF->getExtdefs();
  if (Index < Exts.size() &&
      Exts[Index].kind == omf::ExtdefKind::Communal)
    return Exts[Index].size;
  return 0;
}

Expected<uint32_t>
OMFObjectFileAdapter::getSymbolFlags(DataRefImpl Symb) const {
  size_t Index = Symb.d.a;
  auto Pubs = OMF->getPubdefs();
  auto Comdats = OMF->getComdats();
  auto Exts = OMF->getExtdefs();
  size_t NumComdats = Comdats.empty() ? 0 : Comdats.size() - 1;

  if (Index < Pubs.size()) {
    uint32_t Flags = Pubs[Index].isLocal ? BasicSymbolRef::SF_None
                                         : BasicSymbolRef::SF_Global;
    if (Pubs[Index].segIndex == 0)
      Flags |= BasicSymbolRef::SF_Absolute;
    return Flags;
  }
  Index -= Pubs.size();
  if (Index < NumComdats)
    return Comdats[Index + 1].isLocal ? BasicSymbolRef::SF_None
                                      : BasicSymbolRef::SF_Global;
  Index -= NumComdats;
  if (Index < Exts.size()) {
    uint32_t Flags = Exts[Index].isLocal ? BasicSymbolRef::SF_None
                                         : BasicSymbolRef::SF_Global;
    if (Exts[Index].kind == omf::ExtdefKind::Communal)
      Flags |= BasicSymbolRef::SF_Common;
    else
      Flags |= BasicSymbolRef::SF_Undefined;
    for (const auto &Weak : OMF->getWeakExternals())
      if (Weak.weakIndex == Index + 1)
        Flags |= BasicSymbolRef::SF_Weak;
    return Flags;
  }
  return BasicSymbolRef::SF_Global;
}

Expected<SymbolRef::Type>
OMFObjectFileAdapter::getSymbolType(DataRefImpl Symb) const {
  size_t Index = Symb.d.a;
  auto Pubs = OMF->getPubdefs();
  if (Index < Pubs.size()) {
    const auto &P = Pubs[Index];
    if (P.segIndex == 0)
      return SymbolRef::ST_Other;
    DataRefImpl DRI;
    DRI.d.a = P.segIndex - 1;
    return isSectionText(DRI) ? SymbolRef::ST_Function : SymbolRef::ST_Data;
  }
  Index -= Pubs.size();
  size_t NumComdat =
      OMF->getComdats().empty() ? 0 : OMF->getComdats().size() - 1;
  if (Index < NumComdat) {
    DataRefImpl DRI;
    DRI.d.a = NumSegmentSections + Index;
    return isSectionText(DRI) ? SymbolRef::ST_Function : SymbolRef::ST_Data;
  }
  Index -= NumComdat;
  auto Exts = OMF->getExtdefs();
  if (Index < Exts.size() &&
      Exts[Index].kind == omf::ExtdefKind::Communal)
    return SymbolRef::ST_Data;
  return SymbolRef::ST_Unknown;
}

Expected<section_iterator>
OMFObjectFileAdapter::getSymbolSection(DataRefImpl Symb) const {
  size_t Index = Symb.d.a;
  auto Pubs = OMF->getPubdefs();
  if (Index < Pubs.size()) {
    uint16_t Seg = Pubs[Index].segIndex;
    if (Seg > 0 && Seg <= NumSegmentSections) {
      DataRefImpl DRI;
      DRI.d.a = Seg - 1;
      return section_iterator(SectionRef(DRI, this));
    }
    return section_end();
  }
  Index -= Pubs.size();
  size_t NumComdat =
      OMF->getComdats().empty() ? 0 : OMF->getComdats().size() - 1;
  if (Index < NumComdat) {
    DataRefImpl DRI;
    DRI.d.a = NumSegmentSections + Index;
    return section_iterator(SectionRef(DRI, this));
  }
  return section_end();
}

relocation_iterator
OMFObjectFileAdapter::section_rel_begin(DataRefImpl Sec) const {
  DataRefImpl DRI;
  DRI.d.a = Sec.d.a;
  DRI.d.b = 0;
  return relocation_iterator(RelocationRef(DRI, this));
}

relocation_iterator
OMFObjectFileAdapter::section_rel_end(DataRefImpl Sec) const {
  DataRefImpl DRI;
  DRI.d.a = Sec.d.a;
  DRI.d.b = Sec.d.a < SectionFixups.size()
                ? static_cast<uint32_t>(SectionFixups[Sec.d.a].size())
                : 0;
  return relocation_iterator(RelocationRef(DRI, this));
}

void OMFObjectFileAdapter::moveRelocationNext(DataRefImpl &Rel) const {
  ++Rel.d.b;
}

uint64_t
OMFObjectFileAdapter::getRelocationOffset(DataRefImpl Rel) const {
  if (Rel.d.a >= SectionFixups.size() ||
      Rel.d.b >= SectionFixups[Rel.d.a].size())
    return 0;
  size_t FixIndex = SectionFixups[Rel.d.a][Rel.d.b];
  auto Fixups = OMF->getFixups();
  auto DataRecords = OMF->getLedataRecords();
  if (FixIndex >= Fixups.size())
    return 0;
  const auto &Fix = Fixups[FixIndex];
  return Fix.ledataIndex < DataRecords.size()
             ? uint64_t(DataRecords[Fix.ledataIndex].offset) +
                   Fix.locationOffset
             : 0;
}

symbol_iterator
OMFObjectFileAdapter::getRelocationSymbol(DataRefImpl Rel) const {
  DataRefImpl End;
  End.d.a = static_cast<uint32_t>(NumSymbols);
  if (Rel.d.a >= SectionFixups.size() ||
      Rel.d.b >= SectionFixups[Rel.d.a].size())
    return symbol_iterator(SymbolRef(End, this));

  size_t FixIndex = SectionFixups[Rel.d.a][Rel.d.b];
  auto Fixups = OMF->getFixups();
  if (FixIndex >= Fixups.size())
    return symbol_iterator(SymbolRef(End, this));
  const auto &Fix = Fixups[FixIndex];
  if (Fix.targetMethod != 2 || Fix.targetIndex == 0)
    return symbol_iterator(SymbolRef(End, this));

  size_t NumPub = OMF->getPubdefs().size();
  size_t NumComdat =
      OMF->getComdats().empty() ? 0 : OMF->getComdats().size() - 1;
  DataRefImpl DRI;
  DRI.d.a = static_cast<uint32_t>(NumPub + NumComdat + Fix.targetIndex - 1);
  return symbol_iterator(SymbolRef(DRI, this));
}

uint64_t OMFObjectFileAdapter::getRelocationType(DataRefImpl Rel) const {
  if (Rel.d.a >= SectionFixups.size() ||
      Rel.d.b >= SectionFixups[Rel.d.a].size())
    return 0;
  size_t FixIndex = SectionFixups[Rel.d.a][Rel.d.b];
  auto Fixups = OMF->getFixups();
  if (FixIndex >= Fixups.size())
    return 0;
  const auto &Fix = Fixups[FixIndex];
  return Fix.locationType | (Fix.isSelfRelative ? 0x100u : 0u) |
         (Fix.loaderResolved ? 0x200u : 0u);
}

void OMFObjectFileAdapter::getRelocationTypeName(
    DataRefImpl Rel, SmallVectorImpl<char> &Result) const {
  uint64_t Type = getRelocationType(Rel);
  bool Self = Type & 0x100;
  bool Loader = Type & 0x200;
  uint8_t Loc = Type & 0xff;
  StringRef Name;
  switch (Loc) {
  case 0:
    Name = Self ? "LOBYTE_REL" : "LOBYTE";
    break;
  case 1:
    Name = Self ? "OFFSET16_REL" : "OFFSET16";
    break;
  case 2:
    Name = Self ? "BASE_REL" : "BASE";
    break;
  case 3:
    Name = Self ? "POINTER16_REL" : "POINTER16";
    break;
  case 4:
    Name = Self ? "HIBYTE_REL" : "HIBYTE";
    break;
  case 5:
    Name = Loader ? "OFFSET16_LOADER" : "OFFSET16_ALT";
    break;
  case 9:
    Name = Self ? "OFFSET32_REL" : "OFFSET32";
    break;
  case 11:
    Name = Self ? "POINTER48_REL" : "POINTER48";
    break;
  case 13:
    Name = "OFFSET32_LOADER";
    break;
  default:
    Name = "UNKNOWN";
    break;
  }
  Result.append(Name.begin(), Name.end());
}
