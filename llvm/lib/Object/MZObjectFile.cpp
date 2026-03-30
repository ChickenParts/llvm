//===- MZObjectFile.cpp - MZ EXE object file reader -----------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Reader for DOS MZ EXE files, exposing them through the ObjectFile interface
// for llvm-objdump and llvm-readobj.
//
//===----------------------------------------------------------------------===//

#include "llvm/Object/MZObjectFile.h"
#include "llvm/Support/Endian.h"
#include "llvm/Support/Error.h"

using namespace llvm;
using namespace llvm::object;
using namespace llvm::support::endian;

bool MZObjectFile::isMZFile(MemoryBufferRef Buf) {
  StringRef Data = Buf.getBuffer();
  if (Data.size() < 28)
    return false;
  uint16_t Sig = read16le(Data.data());
  return Sig == 0x5A4D; // 'MZ'
}

Expected<std::unique_ptr<ObjectFile>>
ObjectFile::createMZObjectFile(MemoryBufferRef Object) {
  Error Err = Error::success();
  auto Ret = std::make_unique<MZObjectFile>(Object, Err);
  if (Err)
    return std::move(Err);
  return std::move(Ret);
}

MZObjectFile::MZObjectFile(MemoryBufferRef Object, Error &Err)
    : ObjectFile(Binary::ID_MZ, Object) {
  ErrorAsOutParameter ErrAsOutParam(Err);

  StringRef Data = Object.getBuffer();
  if (Data.size() < 28) {
    Err = createStringError(object_error::parse_failed,
                            "MZ file too small for header");
    return;
  }

  const uint8_t *Buf = reinterpret_cast<const uint8_t *>(Data.data());

  uint16_t Sig = read16le(Buf + 0);
  if (Sig != 0x5A4D) {
    Err = createStringError(object_error::parse_failed,
                            "not an MZ executable (bad signature)");
    return;
  }

  uint16_t LastPageSize = read16le(Buf + 2);
  uint16_t NumPages = read16le(Buf + 4);
  uint16_t NumRelocs = read16le(Buf + 6);
  uint16_t HdrParas = read16le(Buf + 8);
  // uint16_t MinAlloc = read16le(Buf + 10);
  // uint16_t MaxAlloc = read16le(Buf + 12);
  InitSS = read16le(Buf + 14);
  InitSP = read16le(Buf + 16);
  // uint16_t Checksum = read16le(Buf + 18);
  InitIP = read16le(Buf + 20);
  InitCS = read16le(Buf + 22);
  uint16_t RelocTableOfs = read16le(Buf + 24);
  // uint16_t OverlayNum = read16le(Buf + 26);

  HeaderSize = static_cast<uint32_t>(HdrParas) * 16;

  // Compute total file size from pages.
  uint32_t TotalFileSize;
  if (NumPages == 0) {
    TotalFileSize = 0;
  } else {
    TotalFileSize = (static_cast<uint32_t>(NumPages) - 1) * 512;
    TotalFileSize += (LastPageSize ? LastPageSize : 512);
  }

  // Image size is everything after the header (or up to actual file end).
  if (HeaderSize > Data.size()) {
    Err = createStringError(object_error::parse_failed,
                            "MZ header size exceeds file size");
    return;
  }
  ImageSize = std::min(static_cast<uint32_t>(Data.size()), TotalFileSize) -
              HeaderSize;

  // Parse relocation table.
  if (NumRelocs > 0) {
    if (RelocTableOfs + static_cast<uint32_t>(NumRelocs) * 4 > Data.size()) {
      Err = createStringError(object_error::parse_failed,
                              "MZ relocation table extends past end of file");
      return;
    }
    for (uint16_t I = 0; I < NumRelocs; ++I) {
      uint32_t Off = RelocTableOfs + I * 4;
      MZRelocation Reloc;
      Reloc.offset = read16le(Buf + Off);
      Reloc.segment = read16le(Buf + Off + 2);
      Relocations.push_back(Reloc);
    }
  }
}

// -- Section interface --
// We present one section: index 0 = .text (the program image).

section_iterator MZObjectFile::section_begin() const {
  DataRefImpl Sec;
  Sec.d.a = 0;
  return section_iterator(SectionRef(Sec, this));
}

section_iterator MZObjectFile::section_end() const {
  DataRefImpl Sec;
  Sec.d.a = 1; // past-the-end
  return section_iterator(SectionRef(Sec, this));
}

void MZObjectFile::moveSectionNext(DataRefImpl &Sec) const { ++Sec.d.a; }

Expected<StringRef> MZObjectFile::getSectionName(DataRefImpl Sec) const {
  return StringRef(".text");
}

uint64_t MZObjectFile::getSectionAddress(DataRefImpl Sec) const { return 0; }

uint64_t MZObjectFile::getSectionIndex(DataRefImpl Sec) const {
  return Sec.d.a;
}

uint64_t MZObjectFile::getSectionSize(DataRefImpl Sec) const {
  return ImageSize;
}

Expected<ArrayRef<uint8_t>>
MZObjectFile::getSectionContents(DataRefImpl Sec) const {
  return ArrayRef<uint8_t>(base() + HeaderSize, ImageSize);
}

uint64_t MZObjectFile::getSectionAlignment(DataRefImpl Sec) const {
  return 16; // paragraph alignment
}

bool MZObjectFile::isSectionCompressed(DataRefImpl Sec) const { return false; }
bool MZObjectFile::isSectionText(DataRefImpl Sec) const { return true; }
bool MZObjectFile::isSectionData(DataRefImpl Sec) const { return false; }
bool MZObjectFile::isSectionBSS(DataRefImpl Sec) const { return false; }
bool MZObjectFile::isSectionVirtual(DataRefImpl Sec) const { return false; }

// -- Relocation interface --

relocation_iterator MZObjectFile::section_rel_begin(DataRefImpl Sec) const {
  DataRefImpl Rel;
  Rel.d.a = 0;
  return relocation_iterator(RelocationRef(Rel, this));
}

relocation_iterator MZObjectFile::section_rel_end(DataRefImpl Sec) const {
  DataRefImpl Rel;
  Rel.d.a = Relocations.size();
  return relocation_iterator(RelocationRef(Rel, this));
}

void MZObjectFile::moveRelocationNext(DataRefImpl &Rel) const { ++Rel.d.a; }

uint64_t MZObjectFile::getRelocationOffset(DataRefImpl Rel) const {
  const auto &R = Relocations[Rel.d.a];
  return static_cast<uint64_t>(R.segment) * 16 + R.offset;
}

symbol_iterator MZObjectFile::getRelocationSymbol(DataRefImpl Rel) const {
  return symbol_end();
}

uint64_t MZObjectFile::getRelocationType(DataRefImpl Rel) const {
  return 0; // MZ segment fixup
}

void MZObjectFile::getRelocationTypeName(
    DataRefImpl Rel, SmallVectorImpl<char> &Result) const {
  StringRef Name("MZ_SEG16");
  Result.append(Name.begin(), Name.end());
}

// -- Symbol interface (MZ has no symbol table) --

void MZObjectFile::moveSymbolNext(DataRefImpl &Symb) const {}

basic_symbol_iterator MZObjectFile::symbol_begin() const {
  DataRefImpl Sym;
  return basic_symbol_iterator(SymbolRef(Sym, this));
}

basic_symbol_iterator MZObjectFile::symbol_end() const {
  return symbol_begin();
}

Expected<StringRef> MZObjectFile::getSymbolName(DataRefImpl Symb) const {
  return StringRef();
}

Expected<uint64_t> MZObjectFile::getSymbolAddress(DataRefImpl Symb) const {
  return 0;
}

uint64_t MZObjectFile::getSymbolValueImpl(DataRefImpl Symb) const { return 0; }

uint64_t MZObjectFile::getCommonSymbolSizeImpl(DataRefImpl Symb) const {
  return 0;
}

Expected<SymbolRef::Type>
MZObjectFile::getSymbolType(DataRefImpl Symb) const {
  return SymbolRef::ST_Unknown;
}

Expected<section_iterator>
MZObjectFile::getSymbolSection(DataRefImpl Symb) const {
  return section_end();
}

Expected<uint32_t> MZObjectFile::getSymbolFlags(DataRefImpl Symb) const {
  return 0;
}

Expected<uint64_t> MZObjectFile::getStartAddress() const {
  // Entry point as a linear address: CS*16 + IP.
  return static_cast<uint64_t>(InitCS) * 16 + InitIP;
}
