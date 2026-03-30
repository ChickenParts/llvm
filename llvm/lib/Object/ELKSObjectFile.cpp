//===- ELKSObjectFile.cpp - ELKS a.out object file reader -----------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Reader for ELKS a.out executables, exposing them through the ObjectFile
// interface for llvm-objdump and llvm-readobj.
//
//===----------------------------------------------------------------------===//

#include "llvm/Object/ELKSObjectFile.h"
#include "llvm/Support/Endian.h"
#include "llvm/Support/Error.h"

using namespace llvm;
using namespace llvm::object;
using namespace llvm::support::endian;

bool ELKSObjectFile::isELKSFile(MemoryBufferRef Buf) {
  StringRef Data = Buf.getBuffer();
  if (Data.size() < HeaderSize)
    return false;
  uint32_t Magic = read32le(Data.data());
  return Magic == 0x0301;
}

Expected<std::unique_ptr<ObjectFile>>
ObjectFile::createELKSObjectFile(MemoryBufferRef Object) {
  Error Err = Error::success();
  auto Ret = std::make_unique<ELKSObjectFile>(Object, Err);
  if (Err)
    return std::move(Err);
  return std::move(Ret);
}

ELKSObjectFile::ELKSObjectFile(MemoryBufferRef Object, Error &Err)
    : ObjectFile(Binary::ID_ELKS, Object) {
  ErrorAsOutParameter ErrAsOutParam(Err);

  StringRef Data = Object.getBuffer();
  if (Data.size() < HeaderSize) {
    Err = createStringError(object_error::parse_failed,
                            "ELKS a.out file too small for header");
    return;
  }

  const uint8_t *Buf = reinterpret_cast<const uint8_t *>(Data.data());

  uint32_t Magic = read32le(Buf + 0);
  if (Magic != 0x0301) {
    Err = createStringError(object_error::parse_failed,
                            "not an ELKS a.out executable (bad magic)");
    return;
  }

  uint8_t HLen = Buf[4];
  if (HLen != 32) {
    Err = createStringError(object_error::parse_failed,
                            "unexpected ELKS header length: " +
                                Twine(static_cast<unsigned>(HLen)));
    return;
  }

  // uint16_t Version = read16le(Buf + 6);
  TextSize = read16le(Buf + 8);
  DataSize = read16le(Buf + 10);
  BSSSize = read16le(Buf + 12);
  EntryPoint = read16le(Buf + 14);
  // uint16_t ChMem = read16le(Buf + 16);
  // uint16_t MinStack = read16le(Buf + 18);
  // uint32_t Syms = read32le(Buf + 20); // typically 0 for stripped

  // Validate that text + data fit in the file.
  uint32_t RequiredSize = HeaderSize + TextSize + DataSize;
  if (RequiredSize > Data.size()) {
    Err = createStringError(object_error::unexpected_eof,
                            "ELKS text+data extend past end of file");
    return;
  }

  // Count sections: always .text; .data if DataSize > 0; .bss if BSSSize > 0.
  NumSections = 1;
  if (DataSize > 0)
    NumSections = 2;
  if (BSSSize > 0)
    NumSections = (DataSize > 0) ? 3 : 2;
}

// -- Section interface --
// index 0: .text
// index 1: .data (if present)
// index 2: .bss  (if present, may be index 1 if no .data)

section_iterator ELKSObjectFile::section_begin() const {
  DataRefImpl Sec;
  Sec.d.a = 0;
  return section_iterator(SectionRef(Sec, this));
}

section_iterator ELKSObjectFile::section_end() const {
  DataRefImpl Sec;
  Sec.d.a = NumSections;
  return section_iterator(SectionRef(Sec, this));
}

void ELKSObjectFile::moveSectionNext(DataRefImpl &Sec) const { ++Sec.d.a; }

Expected<StringRef> ELKSObjectFile::getSectionName(DataRefImpl Sec) const {
  // Determine which logical section this index represents.
  unsigned Idx = Sec.d.a;
  if (Idx == 0)
    return StringRef(".text");
  if (DataSize > 0 && Idx == 1)
    return StringRef(".data");
  // If we get here, it's .bss.
  return StringRef(".bss");
}

uint64_t ELKSObjectFile::getSectionAddress(DataRefImpl Sec) const {
  unsigned Idx = Sec.d.a;
  if (Idx == 0)
    return 0;
  if (DataSize > 0 && Idx == 1)
    return TextSize; // data follows text in memory
  // BSS follows data (or text if no data).
  return static_cast<uint64_t>(TextSize) + DataSize;
}

uint64_t ELKSObjectFile::getSectionIndex(DataRefImpl Sec) const {
  return Sec.d.a;
}

uint64_t ELKSObjectFile::getSectionSize(DataRefImpl Sec) const {
  unsigned Idx = Sec.d.a;
  if (Idx == 0)
    return TextSize;
  if (DataSize > 0 && Idx == 1)
    return DataSize;
  return BSSSize;
}

Expected<ArrayRef<uint8_t>>
ELKSObjectFile::getSectionContents(DataRefImpl Sec) const {
  unsigned Idx = Sec.d.a;
  if (Idx == 0)
    return ArrayRef<uint8_t>(base() + HeaderSize, TextSize);
  if (DataSize > 0 && Idx == 1)
    return ArrayRef<uint8_t>(base() + HeaderSize + TextSize, DataSize);
  // BSS has no file contents.
  return ArrayRef<uint8_t>();
}

uint64_t ELKSObjectFile::getSectionAlignment(DataRefImpl Sec) const {
  return 1;
}

bool ELKSObjectFile::isSectionCompressed(DataRefImpl Sec) const {
  return false;
}

bool ELKSObjectFile::isSectionText(DataRefImpl Sec) const {
  return Sec.d.a == 0;
}

bool ELKSObjectFile::isSectionData(DataRefImpl Sec) const {
  return DataSize > 0 && Sec.d.a == 1;
}

bool ELKSObjectFile::isSectionBSS(DataRefImpl Sec) const {
  unsigned Idx = Sec.d.a;
  if (DataSize > 0)
    return Idx == 2;
  return Idx == 1 && BSSSize > 0;
}

bool ELKSObjectFile::isSectionVirtual(DataRefImpl Sec) const {
  return isSectionBSS(Sec);
}

// -- Relocation interface (none for MVP) --

relocation_iterator ELKSObjectFile::section_rel_begin(DataRefImpl Sec) const {
  DataRefImpl Rel;
  Rel.d.a = 0;
  return relocation_iterator(RelocationRef(Rel, this));
}

relocation_iterator ELKSObjectFile::section_rel_end(DataRefImpl Sec) const {
  return section_rel_begin(Sec);
}

void ELKSObjectFile::moveRelocationNext(DataRefImpl &Rel) const {}

uint64_t ELKSObjectFile::getRelocationOffset(DataRefImpl Rel) const {
  return 0;
}

symbol_iterator ELKSObjectFile::getRelocationSymbol(DataRefImpl Rel) const {
  return symbol_end();
}

uint64_t ELKSObjectFile::getRelocationType(DataRefImpl Rel) const { return 0; }

void ELKSObjectFile::getRelocationTypeName(
    DataRefImpl Rel, SmallVectorImpl<char> &Result) const {}

// -- Symbol interface (ELKS a.out has no symbols in MVP) --

void ELKSObjectFile::moveSymbolNext(DataRefImpl &Symb) const {}

basic_symbol_iterator ELKSObjectFile::symbol_begin() const {
  DataRefImpl Sym;
  return basic_symbol_iterator(SymbolRef(Sym, this));
}

basic_symbol_iterator ELKSObjectFile::symbol_end() const {
  return symbol_begin();
}

Expected<StringRef> ELKSObjectFile::getSymbolName(DataRefImpl Symb) const {
  return StringRef();
}

Expected<uint64_t> ELKSObjectFile::getSymbolAddress(DataRefImpl Symb) const {
  return 0;
}

uint64_t ELKSObjectFile::getSymbolValueImpl(DataRefImpl Symb) const {
  return 0;
}

uint64_t ELKSObjectFile::getCommonSymbolSizeImpl(DataRefImpl Symb) const {
  return 0;
}

Expected<SymbolRef::Type>
ELKSObjectFile::getSymbolType(DataRefImpl Symb) const {
  return SymbolRef::ST_Unknown;
}

Expected<section_iterator>
ELKSObjectFile::getSymbolSection(DataRefImpl Symb) const {
  return section_end();
}

Expected<uint32_t> ELKSObjectFile::getSymbolFlags(DataRefImpl Symb) const {
  return 0;
}

Expected<uint64_t> ELKSObjectFile::getStartAddress() const {
  return static_cast<uint64_t>(EntryPoint);
}
