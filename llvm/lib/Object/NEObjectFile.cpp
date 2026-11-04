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
  if (NEOffset > Data.size() || Data.size() - NEOffset < 2)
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
  if (NEOffset > Data.size() || Data.size() - NEOffset < 64) {
    Err = createStringError(object_error::parse_failed,
                            "NE header extends past end of file");
    return;
  }

  const uint8_t *NE = Buf + NEOffset;
  uint16_t NESig = read16le(NE);
  if (NESig != 0x454E) {
    Err = createStringError(object_error::parse_failed, "bad NE signature");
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

  Flags = read16le(NE + 0x0c);
  AutoData = read16le(NE + 0x0e);
  HeapSize = read16le(NE + 0x10);
  StackSize = read16le(NE + 0x12);
  StackSP = read16le(NE + 0x18);
  StackSS = read16le(NE + 0x1a);
  WindowsVersion = read16le(NE + 0x3e);
  EntryIP = read16le(NE + 0x14);

  EntryCS = read16le(NE + 0x16);

  uint16_t NumSegments = read16le(NE + 0x1C);
  uint16_t SegTableOfs = read16le(NE + 0x22);
  uint16_t AlignShift = read16le(NE + 0x32);
  if (AlignShift == 0)
    AlignShift = 9; // default: 512-byte sectors

  auto InRange = [&](uint64_t Offset, uint64_t Size) {
    return Offset <= Data.size() && Size <= Data.size() - Offset;
  };
  if (AlignShift >= 32) {
    Err = createStringError(object_error::parse_failed,
                            "invalid NE alignment shift");
    return;
  }
  uint16_t NumModules = read16le(NE + 0x1e);
  uint64_t ModuleTable = uint64_t(NEOffset) + read16le(NE + 0x28);
  uint64_t Names = uint64_t(NEOffset) + read16le(NE + 0x2a);
  if (!InRange(ModuleTable, uint64_t(NumModules) * 2) ||
      (NumModules && !InRange(Names, 1))) {
    Err = createStringError(object_error::parse_failed,
                            "invalid NE import tables");
    return;
  }
  // MS-DOS Encyclopedia, Appendix K: imported names are length-prefixed.
  // Bound the table by the next known table or segment data.
  uint64_t NamesEnd = Data.size();
  for (unsigned Offset : {0x04u, 0x22u, 0x24u, 0x26u, 0x28u}) {
    uint16_t Relative = read16le(NE + Offset);
    uint64_t Start = uint64_t(NEOffset) + Relative;
    if (Relative && Start > Names)
      NamesEnd = std::min(NamesEnd, Start);
  }
  uint32_t NonResident = read32le(NE + 0x2c);
  if (NonResident > Names)
    NamesEnd = std::min(NamesEnd, uint64_t(NonResident));
  auto ReadName = [&](uint16_t Offset, StringRef &Name) {
    uint64_t Start = Names + Offset;
    if (Start >= NamesEnd || !InRange(Start, 1))
      return false;
    uint8_t Length = Buf[Start];
    if (uint64_t(Length) > NamesEnd - Start - 1 || !InRange(Start + 1, Length))
      return false;
    Name = Data.substr(Start + 1, Length);
    return true;
  };
  // Parse segment table.

  uint64_t SegTableStart = uint64_t(NEOffset) + SegTableOfs;
  // Each segment table entry is 8 bytes.
  if (!InRange(SegTableStart, uint64_t(NumSegments) * 8)) {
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
    uint64_t FileOffset = uint64_t(Raw.fileOffset) << AlignShift;
    if (FileOffset > UINT32_MAX) {
      Err = createStringError(object_error::parse_failed,
                              "NE segment offset overflow");
      return;
    }
    Seg.fileOffset = FileOffset;

    Seg.fileSize =
        Raw.fileOffset == 0 ? 0 : (Raw.length == 0 ? 65536u : Raw.length);
    Seg.allocSize = Raw.minAllocSize == 0 ? 65536u : Raw.minAllocSize;
    Seg.flags = Raw.flags;
    Seg.isCode = !(Raw.flags & NE_SEG_DATA);

    if (Seg.isCode) {
      Seg.name = (".text" + Twine(CodeIdx++)).str();
    } else {
      Seg.name = (".data" + Twine(DataIdx++)).str();
    }

    // Validate that segment data is within file bounds.
    if (Raw.fileOffset != 0 && !InRange(Seg.fileOffset, Seg.fileSize)) {
      Err = createStringError(object_error::parse_failed,
                              "NE segment " + Twine(I) +
                                  " extends past end of file");
      return;
    }

    if (Raw.fileOffset && Seg.fileOffset > Names)
      NamesEnd = std::min(NamesEnd, uint64_t(Seg.fileOffset));
    Segments.push_back(std::move(Seg));
  }

  for (unsigned I = 0; I < NumModules; ++I) {
    StringRef Name;
    if (!ReadName(read16le(Buf + ModuleTable + I * 2), Name)) {
      Err = createStringError(object_error::parse_failed,
                              "invalid NE module name");
      return;
    }
    ImportModules.push_back(Name);
  }

  // Internal references to movable entries use an ordinal in the entry table.
  auto HasEntry = [&](uint16_t Ordinal) {
    uint64_t Pos = uint64_t(NEOffset) + read16le(NE + 4);
    uint64_t Size = read16le(NE + 6);
    if (!Ordinal || !InRange(Pos, Size))
      return false;
    uint64_t End = Pos + Size;
    unsigned Base = 1;
    while (Pos < End) {
      unsigned Count = Buf[Pos++];
      if (!Count || Pos == End)
        return false;
      unsigned Kind = Buf[Pos++];
      unsigned Width = Kind == 0 ? 0 : Kind == 0xff ? 6 : 3;
      if (uint64_t(Count) * Width > End - Pos)
        return false;
      if (Ordinal >= Base && Ordinal < Base + Count)
        return Kind != 0;
      Base += Count;
      Pos += Count * Width;
    }
    return false;
  };

  // Parse fixed-size relocation records following each initialized segment.
  for (NESegment &Seg : Segments) {
    if (!(Seg.flags & NE_SEG_RELOCINFO))
      continue;
    if (!Seg.fileOffset ||
        !InRange(uint64_t(Seg.fileOffset) + Seg.fileSize, 2)) {
      Err = createStringError(object_error::parse_failed,
                              "invalid NE relocation count");
      return;
    }
    uint64_t Start = uint64_t(Seg.fileOffset) + Seg.fileSize;
    unsigned Count = read16le(Buf + Start);
    Start += 2;
    if (!InRange(Start, uint64_t(Count) * 8)) {
      Err = createStringError(object_error::parse_failed,
                              "truncated NE relocation records");
      return;
    }
    for (unsigned I = 0; I < Count; ++I) {
      const uint8_t *R = Buf + Start + I * 8;
      NERelocation Rel{
          R[0], R[1], read16le(R + 2), read16le(R + 4), read16le(R + 6),
          {},   {}};
      unsigned Width;
      switch (Rel.sourceType & 0x0f) {
      case 0:
        Width = 1;
        break;
      case 2:
      case 5:
        Width = 2;
        break;
      case 3:
        Width = 4;
        break;
      default:
        Err = createStringError(object_error::parse_failed,
                                "unsupported NE relocation source type");
        return;
      }
      uint32_t MemorySize = std::max(Seg.fileSize, Seg.allocSize);
      if (Rel.sourceOffset > MemorySize ||
          Width > MemorySize - Rel.sourceOffset) {
        Err = createStringError(object_error::parse_failed,
                                "invalid NE relocation source offset");
        return;
      }
      unsigned Target = Rel.flags & 3;
      if (Target == 1 || Target == 2) {
        if (!Rel.target1 || Rel.target1 > ImportModules.size()) {
          Err = createStringError(object_error::parse_failed,
                                  "invalid NE relocation module index");
          return;
        }
        Rel.module = ImportModules[Rel.target1 - 1];
        if (Target == 2 && !ReadName(Rel.target2, Rel.procedure)) {
          Err = createStringError(object_error::parse_failed,
                                  "invalid NE imported procedure name");
          return;
        }
      } else if (Target == 0 && (Rel.target1 & 0xff) != 0xff &&
                 (!(Rel.target1 & 0xff) ||
                  (Rel.target1 & 0xff) > Segments.size())) {
        Err = createStringError(object_error::parse_failed,
                                "invalid NE relocation segment index");
        return;
      }
      if (Target == 0 && (Rel.target1 & 0xff) == 0xff &&
          !HasEntry(Rel.target2)) {
        Err = createStringError(object_error::parse_failed,
                                "invalid NE relocation entry ordinal");
        return;
      }
      // Non-additive fixups form a chain of 16-bit source offsets ending at
      // FFFF.
      if (!(Rel.flags & 4)) {
        SmallVector<bool, 0> Seen(MemorySize, false);
        unsigned At = Rel.sourceOffset;
        while (At != 0xffff) {
          if (At >= MemorySize || std::max(Width, 2u) > MemorySize - At ||
              Seen[At]) {
            Err = createStringError(object_error::parse_failed,
                                    "invalid NE relocation chain");
            return;
          }
          Seen[At] = true;
          // Bytes beyond the initialized segment are zero-filled in memory.
          unsigned Low = At < Seg.fileSize ? Buf[Seg.fileOffset + At] : 0;
          unsigned High =
              At + 1 < Seg.fileSize ? Buf[Seg.fileOffset + At + 1] : 0;
          At = Low | (High << 8);
        }
      }
      Seg.relocations.push_back(Rel);
    }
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
  const NESegment &Seg = Segments[Sec.d.a];
  return Seg.fileOffset ? Seg.fileSize : Seg.allocSize;
}

Expected<ArrayRef<uint8_t>>
NEObjectFile::getSectionContents(DataRefImpl Sec) const {
  const NESegment &Seg = Segments[Sec.d.a];
  if (Seg.fileOffset == 0)
    return ArrayRef<uint8_t>(); // uninitialized segment
  return ArrayRef<uint8_t>(base() + Seg.fileOffset, Seg.fileSize);
}

uint64_t NEObjectFile::getSectionAlignment(DataRefImpl Sec) const { return 16; }

bool NEObjectFile::isSectionCompressed(DataRefImpl Sec) const { return false; }

bool NEObjectFile::isSectionText(DataRefImpl Sec) const {
  return Segments[Sec.d.a].isCode;
}

bool NEObjectFile::isSectionData(DataRefImpl Sec) const {
  return !Segments[Sec.d.a].isCode;
}

bool NEObjectFile::isSectionBSS(DataRefImpl Sec) const {
  return Segments[Sec.d.a].fileOffset == 0;
}
bool NEObjectFile::isSectionVirtual(DataRefImpl Sec) const {
  return isSectionBSS(Sec);
}

// -- Relocation interface --
relocation_iterator NEObjectFile::section_rel_begin(DataRefImpl Sec) const {
  DataRefImpl Rel{};
  Rel.d.a = Sec.d.a;
  Rel.d.b = 0;
  return relocation_iterator(RelocationRef(Rel, this));
}
relocation_iterator NEObjectFile::section_rel_end(DataRefImpl Sec) const {
  DataRefImpl Rel{};
  Rel.d.a = Sec.d.a;
  Rel.d.b = Segments[Sec.d.a].relocations.size();
  return relocation_iterator(RelocationRef(Rel, this));
}
void NEObjectFile::moveRelocationNext(DataRefImpl &Rel) const { ++Rel.d.b; }
uint64_t NEObjectFile::getRelocationOffset(DataRefImpl Rel) const {
  return Segments[Rel.d.a].relocations[Rel.d.b].sourceOffset;
}
symbol_iterator NEObjectFile::getRelocationSymbol(DataRefImpl Rel) const {
  return symbol_end();
}
uint64_t NEObjectFile::getRelocationType(DataRefImpl Rel) const {
  return Segments[Rel.d.a].relocations[Rel.d.b].sourceType;
}
void NEObjectFile::getRelocationTypeName(DataRefImpl Rel,
                                         SmallVectorImpl<char> &Result) const {
  StringRef Name;
  switch (getRelocationType(Rel) & 0x0f) {
  case 0:
    Name = "BYTE";
    break;
  case 2:
    Name = "SELECTOR";
    break;
  case 3:
    Name = "POINTER32";
    break;
  case 5:
    Name = "OFFSET16";
    break;
  default:
    Name = "UNKNOWN";
    break;
  }
  Result.append(Name.begin(), Name.end());
}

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

Expected<SymbolRef::Type> NEObjectFile::getSymbolType(DataRefImpl Symb) const {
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
