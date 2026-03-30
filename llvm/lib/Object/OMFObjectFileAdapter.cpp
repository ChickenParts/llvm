//===- OMFObjectFileAdapter.cpp - OMF as ObjectFile -----------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Wraps the OMFObjectFile parser to present OMF .obj files through the
// standard ObjectFile interface used by llvm-objdump, llvm-readobj, etc.
//
//===----------------------------------------------------------------------===//

#include "llvm/Object/OMFObjectFileAdapter.h"
#include "llvm/ADT/StringRef.h"
#include "llvm/Object/Error.h"
#include "llvm/TargetParser/SubtargetFeature.h"
#include <algorithm>

using namespace llvm;
using namespace llvm::object;

//===----------------------------------------------------------------------===//
// Construction
//===----------------------------------------------------------------------===//

OMFObjectFileAdapter::OMFObjectFileAdapter(
    MemoryBufferRef Object, std::unique_ptr<omf::OMFObjectFile> OMFObj)
    : ObjectFile(Binary::ID_OMF, Object), OMF(std::move(OMFObj)) {
  NumSymbols = OMF->getPubdefs().size() + OMF->getExtdefs().size();

  // Detect 32-bit segments.
  for (const auto &Seg : OMF->getSegdefs())
    if (Seg.use32)
      Has32BitSegments = true;

  buildSectionData();
  buildFixupMap();
}

Expected<std::unique_ptr<OMFObjectFileAdapter>>
OMFObjectFileAdapter::create(MemoryBufferRef Object) {
  auto OMFOrErr = omf::OMFObjectFile::create(Object);
  if (!OMFOrErr)
    return OMFOrErr.takeError();

  auto Adapter = std::unique_ptr<OMFObjectFileAdapter>(
      new OMFObjectFileAdapter(Object, std::move(*OMFOrErr)));
  return std::move(Adapter);
}

//===----------------------------------------------------------------------===//
// Section data assembly
//===----------------------------------------------------------------------===//

void OMFObjectFileAdapter::buildSectionData() {
  // Segdefs are 1-based in OMF; index 0 is a dummy.
  auto Segdefs = OMF->getSegdefs();
  size_t NumSegs = Segdefs.size() > 0 ? Segdefs.size() - 1 : 0;
  SectionsData.resize(NumSegs);

  for (size_t I = 0; I < NumSegs; ++I) {
    const auto &Seg = Segdefs[I + 1]; // 1-based
    SectionsData[I].Size = Seg.length;
    SectionsData[I].Data.resize(Seg.length, 0);
  }

  // Overlay LEDATA records into their segment buffers.
  for (const auto &LD : OMF->getLedataRecords()) {
    if (LD.segIndex == 0 || LD.segIndex > NumSegs)
      continue;
    size_t Idx = LD.segIndex - 1;
    auto &Buf = SectionsData[Idx].Data;
    size_t End = LD.offset + LD.data.size();
    if (End > Buf.size())
      Buf.resize(End, 0);
    std::copy(LD.data.begin(), LD.data.end(), Buf.begin() + LD.offset);
  }
}

void OMFObjectFileAdapter::buildFixupMap() {
  auto Segdefs = OMF->getSegdefs();
  size_t NumSegs = Segdefs.size() > 0 ? Segdefs.size() - 1 : 0;
  SectionFixups.resize(NumSegs);

  auto Fixups = OMF->getFixups();
  auto LedataRecords = OMF->getLedataRecords();
  for (size_t I = 0; I < Fixups.size(); ++I) {
    const auto &Fix = Fixups[I];
    if (Fix.ledataIndex >= LedataRecords.size())
      continue;
    uint16_t SegIdx = LedataRecords[Fix.ledataIndex].segIndex;
    if (SegIdx == 0 || SegIdx > NumSegs)
      continue;
    SectionFixups[SegIdx - 1].push_back(I);
  }
}

//===----------------------------------------------------------------------===//
// Architecture / format
//===----------------------------------------------------------------------===//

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

//===----------------------------------------------------------------------===//
// Section iteration
//===----------------------------------------------------------------------===//

// We use DataRefImpl.d.a as a 0-based section index (into SectionsData).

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
  uint32_t Idx = Sec.d.a; // 0-based
  auto Segdefs = OMF->getSegdefs();
  auto LNames = OMF->getLNames();
  // OMF segdefs are 1-based.
  const auto &Seg = Segdefs[Idx + 1];
  if (Seg.nameIndex < LNames.size())
    return StringRef(LNames[Seg.nameIndex]);
  return StringRef("");
}

uint64_t OMFObjectFileAdapter::getSectionAddress(DataRefImpl Sec) const {
  // OMF segments are relocatable; address is 0.
  return 0;
}

uint64_t OMFObjectFileAdapter::getSectionIndex(DataRefImpl Sec) const {
  return Sec.d.a;
}

uint64_t OMFObjectFileAdapter::getSectionSize(DataRefImpl Sec) const {
  return SectionsData[Sec.d.a].Size;
}

Expected<ArrayRef<uint8_t>>
OMFObjectFileAdapter::getSectionContents(DataRefImpl Sec) const {
  const auto &SD = SectionsData[Sec.d.a];
  return ArrayRef<uint8_t>(SD.Data.data(), SD.Data.size());
}

uint64_t OMFObjectFileAdapter::getSectionAlignment(DataRefImpl Sec) const {
  auto Segdefs = OMF->getSegdefs();
  uint8_t Align = Segdefs[Sec.d.a + 1].alignment;
  // OMF alignment field: 0=absolute, 1=byte, 2=word, 3=para(16),
  // 4=page(256 or 4096), 5=dword, 6=page(4096)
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

bool OMFObjectFileAdapter::isSectionCompressed(DataRefImpl Sec) const {
  return false;
}

bool OMFObjectFileAdapter::isSectionText(DataRefImpl Sec) const {
  auto Segdefs = OMF->getSegdefs();
  auto LNames = OMF->getLNames();
  const auto &Seg = Segdefs[Sec.d.a + 1];
  // Heuristic: class name "CODE" or segment name containing "_TEXT".
  StringRef ClassName;
  if (Seg.classIndex < LNames.size())
    ClassName = LNames[Seg.classIndex];
  StringRef SegName;
  if (Seg.nameIndex < LNames.size())
    SegName = LNames[Seg.nameIndex];
  return ClassName.equals_insensitive("CODE") ||
         SegName.contains_insensitive("_TEXT") ||
         SegName.contains_insensitive("TEXT");
}

bool OMFObjectFileAdapter::isSectionData(DataRefImpl Sec) const {
  auto Segdefs = OMF->getSegdefs();
  auto LNames = OMF->getLNames();
  const auto &Seg = Segdefs[Sec.d.a + 1];
  StringRef ClassName;
  if (Seg.classIndex < LNames.size())
    ClassName = LNames[Seg.classIndex];
  StringRef SegName;
  if (Seg.nameIndex < LNames.size())
    SegName = LNames[Seg.nameIndex];
  return ClassName.equals_insensitive("DATA") ||
         ClassName.equals_insensitive("CONST") ||
         SegName.contains_insensitive("_DATA") ||
         SegName.contains_insensitive("CONST");
}

bool OMFObjectFileAdapter::isSectionBSS(DataRefImpl Sec) const {
  auto Segdefs = OMF->getSegdefs();
  auto LNames = OMF->getLNames();
  const auto &Seg = Segdefs[Sec.d.a + 1];
  StringRef ClassName;
  if (Seg.classIndex < LNames.size())
    ClassName = LNames[Seg.classIndex];
  StringRef SegName;
  if (Seg.nameIndex < LNames.size())
    SegName = LNames[Seg.nameIndex];
  return ClassName.equals_insensitive("BSS") ||
         SegName.contains_insensitive("_BSS");
}

bool OMFObjectFileAdapter::isSectionVirtual(DataRefImpl Sec) const {
  return isSectionBSS(Sec);
}

//===----------------------------------------------------------------------===//
// Symbol iteration
//===----------------------------------------------------------------------===//

// Symbol encoding in DataRefImpl:
//   d.a = index into a combined list: [0..numPubdefs) are PUBDEF,
//         [numPubdefs..numPubdefs+numExtdefs) are EXTDEF.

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
  uint32_t Idx = Symb.d.a;
  size_t NumPub = OMF->getPubdefs().size();
  if (Idx < NumPub)
    return StringRef(OMF->getPubdefs()[Idx].name);
  size_t ExtIdx = Idx - NumPub;
  if (ExtIdx < OMF->getExtdefs().size())
    return StringRef(OMF->getExtdefs()[ExtIdx].name);
  return errorCodeToError(object_error::invalid_symbol_index);
}

Expected<uint64_t>
OMFObjectFileAdapter::getSymbolAddress(DataRefImpl Symb) const {
  uint32_t Idx = Symb.d.a;
  size_t NumPub = OMF->getPubdefs().size();
  if (Idx < NumPub)
    return static_cast<uint64_t>(OMF->getPubdefs()[Idx].offset);
  // External symbols have no address.
  return 0;
}

uint64_t OMFObjectFileAdapter::getSymbolValueImpl(DataRefImpl Symb) const {
  uint32_t Idx = Symb.d.a;
  size_t NumPub = OMF->getPubdefs().size();
  if (Idx < NumPub)
    return OMF->getPubdefs()[Idx].offset;
  return 0;
}

uint64_t
OMFObjectFileAdapter::getCommonSymbolSizeImpl(DataRefImpl Symb) const {
  return 0;
}

Expected<uint32_t>
OMFObjectFileAdapter::getSymbolFlags(DataRefImpl Symb) const {
  uint32_t Idx = Symb.d.a;
  size_t NumPub = OMF->getPubdefs().size();
  uint32_t Flags = BasicSymbolRef::SF_None;
  if (Idx < NumPub) {
    Flags |= BasicSymbolRef::SF_Global;
    if (OMF->getPubdefs()[Idx].segIndex == 0)
      Flags |= BasicSymbolRef::SF_Absolute;
  } else {
    Flags |= BasicSymbolRef::SF_Undefined | BasicSymbolRef::SF_Global;
  }
  return Flags;
}

Expected<SymbolRef::Type>
OMFObjectFileAdapter::getSymbolType(DataRefImpl Symb) const {
  uint32_t Idx = Symb.d.a;
  size_t NumPub = OMF->getPubdefs().size();
  if (Idx >= NumPub)
    return SymbolRef::ST_Unknown; // external

  const auto &Pub = OMF->getPubdefs()[Idx];
  if (Pub.segIndex == 0)
    return SymbolRef::ST_Other; // absolute

  // Check if the symbol is in a code section.
  if (Pub.segIndex <= SectionsData.size()) {
    DataRefImpl SecDRI;
    SecDRI.d.a = Pub.segIndex - 1;
    if (isSectionText(SecDRI))
      return SymbolRef::ST_Function;
    return SymbolRef::ST_Data;
  }
  return SymbolRef::ST_Other;
}

Expected<section_iterator>
OMFObjectFileAdapter::getSymbolSection(DataRefImpl Symb) const {
  uint32_t Idx = Symb.d.a;
  size_t NumPub = OMF->getPubdefs().size();
  if (Idx < NumPub) {
    uint16_t SegIdx = OMF->getPubdefs()[Idx].segIndex;
    if (SegIdx > 0 && SegIdx <= SectionsData.size()) {
      DataRefImpl DRI;
      DRI.d.a = SegIdx - 1;
      return section_iterator(SectionRef(DRI, this));
    }
  }
  // Undefined / absolute: return section_end().
  return section_end();
}

//===----------------------------------------------------------------------===//
// Relocation iteration
//===----------------------------------------------------------------------===//

// Relocation encoding in DataRefImpl:
//   d.a = section index (0-based)
//   d.b = index into SectionFixups[d.a] (i.e., local fixup ordinal)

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
  DRI.d.b =
      (Sec.d.a < SectionFixups.size())
          ? static_cast<uint32_t>(SectionFixups[Sec.d.a].size())
          : 0;
  return relocation_iterator(RelocationRef(DRI, this));
}

void OMFObjectFileAdapter::moveRelocationNext(DataRefImpl &Rel) const {
  ++Rel.d.b;
}

uint64_t
OMFObjectFileAdapter::getRelocationOffset(DataRefImpl Rel) const {
  uint32_t SecIdx = Rel.d.a;
  uint32_t FixOrd = Rel.d.b;
  if (SecIdx >= SectionFixups.size() ||
      FixOrd >= SectionFixups[SecIdx].size())
    return 0;
  size_t FixIdx = SectionFixups[SecIdx][FixOrd];
  auto Fixups = OMF->getFixups();
  auto LedataRecords = OMF->getLedataRecords();
  if (FixIdx >= Fixups.size())
    return 0;
  const auto &Fix = Fixups[FixIdx];
  // The fixup offset is relative to the LEDATA record's offset within the
  // segment.
  uint32_t LedataOffset = 0;
  if (Fix.ledataIndex < LedataRecords.size())
    LedataOffset = LedataRecords[Fix.ledataIndex].offset;
  return LedataOffset + Fix.locationOffset;
}

symbol_iterator
OMFObjectFileAdapter::getRelocationSymbol(DataRefImpl Rel) const {
  uint32_t SecIdx = Rel.d.a;
  uint32_t FixOrd = Rel.d.b;
  if (SecIdx >= SectionFixups.size() ||
      FixOrd >= SectionFixups[SecIdx].size()) {
    DataRefImpl Temp;
    return symbol_iterator(SymbolRef(Temp, this));
  }
  size_t FixIdx = SectionFixups[SecIdx][FixOrd];
  auto Fixups = OMF->getFixups();
  if (FixIdx >= Fixups.size()) {
    DataRefImpl Temp;
    return symbol_iterator(SymbolRef(Temp, this));
  }
  const auto &Fix = Fixups[FixIdx];

  // Target method determines what targetIndex refers to:
  // Methods 0,4 = segment index; 1,5 = group index; 2,6 = external index.
  uint8_t Method = Fix.fixMethod & 0x03; // low 2 bits determine category
  if (Method == 2) {
    // External reference: map to our symbol list.
    // Externals start after pubdefs in our combined list.
    uint32_t SymIdx =
        static_cast<uint32_t>(OMF->getPubdefs().size()) + Fix.targetIndex - 1;
    DataRefImpl DRI;
    DRI.d.a = SymIdx;
    return symbol_iterator(SymbolRef(DRI, this));
  }
  // For segment/group targets, return symbol_end() (no named symbol).
  DataRefImpl Temp;
  Temp.d.a = static_cast<uint32_t>(NumSymbols);
  return symbol_iterator(SymbolRef(Temp, this));
}

uint64_t OMFObjectFileAdapter::getRelocationType(DataRefImpl Rel) const {
  uint32_t SecIdx = Rel.d.a;
  uint32_t FixOrd = Rel.d.b;
  if (SecIdx >= SectionFixups.size() ||
      FixOrd >= SectionFixups[SecIdx].size())
    return 0;
  size_t FixIdx = SectionFixups[SecIdx][FixOrd];
  auto Fixups = OMF->getFixups();
  if (FixIdx >= Fixups.size())
    return 0;
  // Encode location type in the low byte and self-relative flag in bit 8.
  const auto &Fix = Fixups[FixIdx];
  return Fix.locationType | (Fix.isSelfRelative ? 0x100u : 0u);
}

void OMFObjectFileAdapter::getRelocationTypeName(
    DataRefImpl Rel, SmallVectorImpl<char> &Result) const {
  uint64_t Type = getRelocationType(Rel);
  bool SelfRel = (Type & 0x100) != 0;
  uint8_t LocType = Type & 0xFF;

  StringRef Name;
  switch (LocType) {
  case 0:
    Name = SelfRel ? "LOBYTE_REL" : "LOBYTE";
    break;
  case 1:
    Name = SelfRel ? "OFFSET16_REL" : "OFFSET16";
    break;
  case 2:
    Name = SelfRel ? "BASE_REL" : "BASE";
    break;
  case 3:
    Name = SelfRel ? "POINTER_REL" : "POINTER";
    break;
  case 4:
    Name = SelfRel ? "HIBYTE_REL" : "HIBYTE";
    break;
  case 5:
  case 9:
    Name = SelfRel ? "OFFSET32_REL" : "OFFSET32";
    break;
  case 11:
    Name = SelfRel ? "POINTER48_REL" : "POINTER48";
    break;
  default:
    Name = "UNKNOWN";
    break;
  }
  Result.append(Name.begin(), Name.end());
}
