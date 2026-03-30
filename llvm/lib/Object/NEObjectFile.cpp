//===- NEObjectFile.cpp - NE (New Executable) reader ----------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Reader for NE (New Executable) files, exposing them through the ObjectFile
// interface for llvm-objdump and llvm-readobj.
//
// NE files start with an MZ DOS stub. At MZ offset 0x3C there is a 32-bit
// offset to the NE header, which begins with the signature 'NE' (0x454E).
//
//===----------------------------------------------------------------------===//

#include "llvm/Object/NEObjectFile.h"
#include "llvm/Support/Endian.h"
#include "llvm/Support/Error.h"

using namespace llvm;
using namespace llvm::object;
using namespace llvm::support::endian;

bool NEObjectFile::isNEFile(MemoryBufferRef Buf) {
  StringRef Data = Buf.getBuffer();
  // Need at least the MZ header with e_lfanew at 0x3C.
  if (Data.size() < 0x40)
    return false;
  uint16_t MZSig = read16le(Data.data());
  if (MZSig != 0x5A4D)
    return false;
  uint32_t NEOffset = read32le(Data.data() + 0x3C);
  if (NEOffset + 2 > Data.size())
    return false;
  uint16_t NESig = read16le(Data.data() + NEOffset);
  return NESig == 0x454E; // 'NE'
}

Expected<std::unique_ptr<ObjectFile>>
ObjectFile::createNEObjectFile(MemoryBufferRef Object) {
  Error Err = Error::success();
  auto Ret = std::make_unique<NEObjectFile>(Object, Err);
  if (Err)
    return std::move(Err);
  return std::move(Ret);
}

NEObjectFile::NEObjectFile(MemoryBufferRef Object, Error &Err)
    : ObjectFile(Binary::ID_NE, Object) {
  ErrorAsOutParameter ErrAsOutParam(Err);

  StringRef Data = Object.getBuffer();
  if (Data.size() < 0x40) {
    Err = createStringError(object_error::parse_failed,
                            "NE file too small for MZ stub");
    return;
  }

  const uint8_t *Buf = reinterpret_cast<const uint8_t *>(Data.data());

  uint16_t MZSig = read16le(Buf);
  if (MZSig != 0x5A4D) {
    Err = createStringError(object_error::parse_failed,
                            "NE file missing MZ stub");
    return;
  }

  uint32_t NEOffset = read32le(Buf + 0x3C);

  // NE header is at least 64 bytes.
  if (NEOffset + 64 > Data.size()) {
    Err = createStringError(object_error::parse_failed,
                            "NE header extends past end of file");
    return;
  }

  const uint8_t *NE = Buf + NEOffset;
  uint16_t NESig = read16le(NE);
  if (NESig != 0x454E) {
    Err = createStringError(object_error::parse_failed,
                            "bad NE signature");
    return;
  }

  // Parse key NE header fields.
  // NE header layout (offsets relative to NE header start):
  //   0x00: 'NE' signature
  //   0x02: linker version, revision
  //   0x04: offset to entry table (relative to NE header)
  //   0x06: size of entry table
  //   0x08: CRC (reserved)
  //   0x0C: flags
  //   0x0E: auto data segment number (1-based)
  //   0x10: initial heap size
  //   0x12: initial stack size
  //   0x14: CS:IP - entry point (IP low, CS high)
  //   0x18: SS:SP - stack pointer
  //   0x1C: number of entries in segment table
  //   0x1E: number of entries in module reference table
  //   0x20: size of non-resident name table
  //   0x22: offset to segment table (relative to NE header)
  //   0x24: offset to resource table
  //   0x26: offset to resident name table
  //   0x28: offset to module reference table
  //   0x2A: offset to imported names table
  //   0x2C: offset to non-resident name table (from start of file!)
  //   0x30: number of moveable entry points
  //   0x32: logical sector alignment shift count
  //   0x34: number of resource segments
  //   0x35: target operating system
  //   0x36: additional flags

  EntryIP = read16le(NE + 0x14);
  EntryCS = read16le(NE + 0x16);
  // uint16_t InitSP = read16le(NE + 0x18);
  // uint16_t InitSS = read16le(NE + 0x1A);

  uint16_t NumSegments = read16le(NE + 0x1C);
  uint16_t SegTableOfs = read16le(NE + 0x22);
  uint16_t AlignShift = read16le(NE + 0x32);
  if (AlignShift == 0)
    AlignShift = 9; // default: 512-byte sectors

  // Parse segment table.
  uint32_t SegTableStart = NEOffset + SegTableOfs;
  // Each segment table entry is 8 bytes.
  if (SegTableStart + static_cast<uint32_t>(NumSegments) * 8 > Data.size()) {
    Err = createStringError(object_error::parse_failed,
                            "NE segment table extends past end of file");
    return;
  }

  unsigned CodeIdx = 0, DataIdx = 0;
  for (uint16_t I = 0; I < NumSegments; ++I) {
    const uint8_t *Entry = Buf + SegTableStart + I * 8;
    NESegmentEntry Raw;
    Raw.fileOffset = read16le(Entry + 0);
    Raw.length = read16le(Entry + 2);
    Raw.flags = read16le(Entry + 4);
    Raw.minAllocSize = read16le(Entry + 6);

    NESegment Seg;
    Seg.fileOffset = static_cast<uint32_t>(Raw.fileOffset) << AlignShift;
    Seg.fileSize = Raw.length == 0 ? 65536u : Raw.length;
    Seg.allocSize = Raw.minAllocSize == 0 ? 65536u : Raw.minAllocSize;
    Seg.flags = Raw.flags;
    Seg.isCode = !(Raw.flags & NE_SEG_DATA);

    if (Seg.isCode) {
      Seg.name = (".text" + Twine(CodeIdx++)).str();
    } else {
      Seg.name = (".data" + Twine(DataIdx++)).str();
    }

    // Validate that segment data is within file bounds.
    if (Raw.fileOffset != 0 &&
        Seg.fileOffset + Seg.fileSize > Data.size()) {
      Err = createStringError(object_error::parse_failed,
                              "NE segment " + Twine(I) +
                                  " extends past end of file");
      return;
    }

    Segments.push_back(std::move(Seg));
  }
}

// -- Section interface --

section_iterator NEObjectFile::section_begin() const {
  DataRefImpl Sec;
  Sec.d.a = 0;
  return section_iterator(SectionRef(Sec, this));
}

section_iterator NEObjectFile::section_end() const {
  DataRefImpl Sec;
  Sec.d.a = Segments.size();
  return section_iterator(SectionRef(Sec, this));
}

void NEObjectFile::moveSectionNext(DataRefImpl &Sec) const { ++Sec.d.a; }

Expected<StringRef> NEObjectFile::getSectionName(DataRefImpl Sec) const {
  return StringRef(Segments[Sec.d.a].name);
}

uint64_t NEObjectFile::getSectionAddress(DataRefImpl Sec) const {
  // Each segment is independent in NE; use segment index * 64KB as a
  // synthetic address to keep them separated in disassembly.
  return static_cast<uint64_t>(Sec.d.a) * 0x10000;
}

uint64_t NEObjectFile::getSectionIndex(DataRefImpl Sec) const {
  return Sec.d.a;
}

uint64_t NEObjectFile::getSectionSize(DataRefImpl Sec) const {
  return Segments[Sec.d.a].fileSize;
}

Expected<ArrayRef<uint8_t>>
NEObjectFile::getSectionContents(DataRefImpl Sec) const {
  const NESegment &Seg = Segments[Sec.d.a];
  if (Seg.fileOffset == 0)
    return ArrayRef<uint8_t>(); // uninitialized segment
  return ArrayRef<uint8_t>(base() + Seg.fileOffset, Seg.fileSize);
}

uint64_t NEObjectFile::getSectionAlignment(DataRefImpl Sec) const {
  return 16;
}

bool NEObjectFile::isSectionCompressed(DataRefImpl Sec) const { return false; }

bool NEObjectFile::isSectionText(DataRefImpl Sec) const {
  return Segments[Sec.d.a].isCode;
}

bool NEObjectFile::isSectionData(DataRefImpl Sec) const {
  return !Segments[Sec.d.a].isCode;
}

bool NEObjectFile::isSectionBSS(DataRefImpl Sec) const { return false; }
bool NEObjectFile::isSectionVirtual(DataRefImpl Sec) const { return false; }

// -- Relocation interface (none for MVP) --

relocation_iterator NEObjectFile::section_rel_begin(DataRefImpl Sec) const {
  DataRefImpl Rel;
  Rel.d.a = 0;
  return relocation_iterator(RelocationRef(Rel, this));
}

relocation_iterator NEObjectFile::section_rel_end(DataRefImpl Sec) const {
  return section_rel_begin(Sec);
}

void NEObjectFile::moveRelocationNext(DataRefImpl &Rel) const {}

uint64_t NEObjectFile::getRelocationOffset(DataRefImpl Rel) const { return 0; }

symbol_iterator NEObjectFile::getRelocationSymbol(DataRefImpl Rel) const {
  return symbol_end();
}

uint64_t NEObjectFile::getRelocationType(DataRefImpl Rel) const { return 0; }

void NEObjectFile::getRelocationTypeName(
    DataRefImpl Rel, SmallVectorImpl<char> &Result) const {}

// -- Symbol interface (none for MVP) --

void NEObjectFile::moveSymbolNext(DataRefImpl &Symb) const {}

basic_symbol_iterator NEObjectFile::symbol_begin() const {
  DataRefImpl Sym;
  return basic_symbol_iterator(SymbolRef(Sym, this));
}

basic_symbol_iterator NEObjectFile::symbol_end() const {
  return symbol_begin();
}

Expected<StringRef> NEObjectFile::getSymbolName(DataRefImpl Symb) const {
  return StringRef();
}

Expected<uint64_t> NEObjectFile::getSymbolAddress(DataRefImpl Symb) const {
  return 0;
}

uint64_t NEObjectFile::getSymbolValueImpl(DataRefImpl Symb) const { return 0; }

uint64_t NEObjectFile::getCommonSymbolSizeImpl(DataRefImpl Symb) const {
  return 0;
}

Expected<SymbolRef::Type>
NEObjectFile::getSymbolType(DataRefImpl Symb) const {
  return SymbolRef::ST_Unknown;
}

Expected<section_iterator>
NEObjectFile::getSymbolSection(DataRefImpl Symb) const {
  return section_end();
}

Expected<uint32_t> NEObjectFile::getSymbolFlags(DataRefImpl Symb) const {
  return 0;
}

Expected<uint64_t> NEObjectFile::getStartAddress() const {
  // Entry point: CS is 1-based segment number. Return as synthetic address.
  if (EntryCS == 0)
    return 0;
  return static_cast<uint64_t>(EntryCS - 1) * 0x10000 + EntryIP;
}
