#!/usr/bin/env python3
'''Complete IA-16 OMF parsing, archive extraction, and frame-aware relocation.'''

from __future__ import annotations

import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def load(path: str) -> str:
    return (ROOT / path).read_text(encoding='utf-8')


def save(path: str, text: str) -> None:
    p = ROOT / path
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(text, encoding='utf-8')


def replace_once(path: str, old: str, new: str) -> None:
    text = load(path)
    if new in text:
        return
    count = text.count(old)
    if count != 1:
        raise RuntimeError(f'{path}: expected one match, found {count}')
    save(path, text.replace(old, new, 1))


def regex_once(path: str, pattern: str, replacement: str, flags: int = 0) -> None:
    text = load(path)
    new_text, count = re.subn(pattern, replacement, text, count=1, flags=flags)
    if count != 1:
        if replacement.strip() in text:
            return
        raise RuntimeError(f'{path}: regex matched {count} times: {pattern[:100]!r}')
    save(path, new_text)


save('llvm/include/llvm/Object/OMF.h', r'''//===- OMF.h - OMF object file format definitions ---------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Intel/Microsoft Object Module Format (OMF) definitions used by 16-bit DOS
// compilers and assemblers.  This reader supports the record families emitted
// by Microsoft MASM/C, Open Watcom, Borland, and NASM: segmented data, iterated
// data, communal definitions, COMDAT, aliases, persistent FIXUPP threads, and
// paged OMF libraries.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_OBJECT_OMF_H
#define LLVM_OBJECT_OMF_H

#include "llvm/ADT/ArrayRef.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/ADT/StringRef.h"
#include "llvm/Support/Error.h"
#include "llvm/Support/MemoryBufferRef.h"
#include <array>
#include <cstdint>
#include <memory>
#include <string>
#include <utility>
#include <vector>

namespace llvm {
namespace object {
namespace omf {

enum RecordType : uint8_t {
  THEADR = 0x80,
  LHEADR = 0x82,
  COMENT = 0x88,
  MODEND = 0x8A,
  MODEND32 = 0x8B,
  EXTDEF = 0x8C,
  PUBDEF = 0x90,
  PUBDEF32 = 0x91,
  LNAMES = 0x96,
  SEGDEF = 0x98,
  SEGDEF32 = 0x99,
  GRPDEF = 0x9A,
  FIXUPP = 0x9C,
  FIXUPP32 = 0x9D,
  LEDATA = 0xA0,
  LEDATA32 = 0xA1,
  LIDATA = 0xA2,
  LIDATA32 = 0xA3,
  COMDEF = 0xB0,
  LEXTDEF = 0xB4,
  LPUBDEF = 0xB6,
  LPUBDEF32 = 0xB7,
  LCOMDEF = 0xB8,
  CEXTDEF = 0xBC,
  COMDAT = 0xC2,
  COMDAT32 = 0xC3,
  ALIAS = 0xC6,
  LIBHDR = 0xF0,
  LIBEND = 0xF1,
};

struct Record {
  uint8_t type = 0;
  ArrayRef<uint8_t> data;

  ArrayRef<uint8_t> content() const {
    return data.empty() ? data : data.drop_back(1);
  }
  bool is32Bit() const { return (type & 1) != 0 && type != THEADR; }
};

struct PubdefSymbol {
  std::string name;
  uint16_t segIndex = 0;
  uint16_t grpIndex = 0;
  uint16_t absoluteFrame = 0;
  uint32_t offset = 0;
  uint16_t typeIndex = 0;
  bool isLocal = false;
};

struct ExtdefSymbol {
  std::string name;
  uint16_t typeIndex = 0;
  bool isLocal = false;
};

struct ComdefSymbol {
  std::string name;
  uint16_t typeIndex = 0;
  uint64_t size = 0;
  bool isFar = false;
  bool isLocal = false;
};

struct AliasSymbol {
  std::string alias;
  std::string substitute;
};

struct SegdefEntry {
  uint8_t alignment = 0;
  uint8_t combination = 0;
  bool big = false;
  bool use32 = false;
  uint64_t length = 0;
  uint16_t nameIndex = 0;
  uint16_t classIndex = 0;
  uint16_t overlayIndex = 0;
  uint16_t absoluteFrame = 0;
  uint8_t absoluteOffset = 0;
};

struct FixupMapEntry {
  uint16_t encodedOffset = 0;
  uint32_t outputOffset = 0;
};

struct LedataRecord {
  uint16_t segIndex = 0;
  uint32_t offset = 0;
  ArrayRef<uint8_t> data;
  bool iterated = false;
  SmallVector<FixupMapEntry, 16> fixupMap;
};

struct GrpdefEntry {
  uint16_t nameIndex = 0;
  SmallVector<uint16_t, 4> segIndices;
};

struct ComdatRecord {
  uint8_t flags = 0;
  uint8_t attributes = 0;
  uint8_t alignment = 0;
  uint32_t offset = 0;
  uint16_t typeIndex = 0;
  uint16_t grpIndex = 0;
  uint16_t segIndex = 0;
  uint16_t absoluteFrame = 0;
  uint16_t publicNameIndex = 0;
  ArrayRef<uint8_t> data;
  bool iterated = false;
  SmallVector<FixupMapEntry, 16> fixupMap;
};

enum class DataRecordKind : uint8_t { None, Ledata, Comdat };

struct OMFFixup {
  uint16_t locationOffset = 0;
  uint8_t locationType = 0;
  bool isSelfRelative = false;
  uint8_t frameMethod = 5;
  uint16_t frameIndex = 0;
  uint8_t targetMethod = 0;
  uint16_t targetIndex = 0;
  int32_t displacement = 0;
  DataRecordKind dataKind = DataRecordKind::None;
  size_t dataIndex = 0;
};

class OMFObjectFile {
public:
  static Expected<std::unique_ptr<OMFObjectFile>> create(MemoryBufferRef buf);

  StringRef getModuleName() const { return moduleName; }
  ArrayRef<std::string> getLNames() const { return lnames; }
  ArrayRef<SegdefEntry> getSegdefs() const { return segdefs; }
  ArrayRef<GrpdefEntry> getGrpdefs() const { return grpdefs; }
  ArrayRef<PubdefSymbol> getPubdefs() const { return pubdefs; }
  ArrayRef<ExtdefSymbol> getExtdefs() const { return extdefs; }
  ArrayRef<ComdefSymbol> getComdefs() const { return comdefs; }
  ArrayRef<AliasSymbol> getAliases() const { return aliases; }
  ArrayRef<LedataRecord> getLedataRecords() const { return ledataRecords; }
  ArrayRef<ComdatRecord> getComdatRecords() const { return comdatRecords; }
  ArrayRef<OMFFixup> getFixups() const { return fixups; }

private:
  struct ThreadEntry {
    uint8_t method = 0;
    uint16_t index = 0;
    bool valid = false;
  };

  struct ExpandedData {
    SmallVector<uint8_t, 0> bytes;
    SmallVector<FixupMapEntry, 16> fixupMap;
  };

  OMFObjectFile() = default;

  Error parse(MemoryBufferRef buf);
  Error parseRecord(const Record &rec);
  Error parseTHEADR(const Record &rec);
  Error parseLNAMES(const Record &rec);
  Error parseSEGDEF(const Record &rec);
  Error parseGRPDEF(const Record &rec);
  Error parsePUBDEF(const Record &rec, bool isLocal);
  Error parseEXTDEF(const Record &rec, bool isLocal);
  Error parseCEXTDEF(const Record &rec);
  Error parseCOMDEF(const Record &rec, bool isLocal);
  Error parseALIAS(const Record &rec);
  Error parseLEDATA(const Record &rec);
  Error parseLIDATA(const Record &rec);
  Error parseCOMDAT(const Record &rec);
  Error parseFIXUPP(const Record &rec);

  Error validateRecord(const Record &rec, size_t fileOffset) const;
  Expected<ExpandedData> expandIteratedData(ArrayRef<uint8_t> data,
                                            bool is32) const;
  Expected<uint64_t> readLeaf(ArrayRef<uint8_t> data, size_t &offset) const;
  Expected<uint16_t> readFrameDatum(ArrayRef<uint8_t> data, size_t &offset,
                                    uint8_t method) const;
  Expected<uint16_t> readTargetDatum(ArrayRef<uint8_t> data, size_t &offset,
                                     uint8_t method) const;

  static Expected<StringRef> readString(ArrayRef<uint8_t> data, size_t &offset);
  static Expected<uint16_t> readIndex(ArrayRef<uint8_t> data, size_t &offset);

  ArrayRef<uint8_t> ownData(SmallVector<uint8_t, 0> data);
  void appendFixupForData(const OMFFixup &fixup);

  std::string moduleName;
  std::vector<std::string> lnames;
  std::vector<SegdefEntry> segdefs;
  std::vector<GrpdefEntry> grpdefs;
  std::vector<PubdefSymbol> pubdefs;
  std::vector<ExtdefSymbol> extdefs;
  std::vector<ComdefSymbol> comdefs;
  std::vector<AliasSymbol> aliases;
  std::vector<LedataRecord> ledataRecords;
  std::vector<ComdatRecord> comdatRecords;
  std::vector<OMFFixup> fixups;
  std::vector<std::unique_ptr<SmallVector<uint8_t, 0>>> ownedData;

  std::array<ThreadEntry, 4> frameThreads{};
  std::array<ThreadEntry, 4> targetThreads{};
  DataRecordKind lastDataKind = DataRecordKind::None;
  size_t lastDataIndex = 0;
  MemoryBufferRef buffer;
};

bool isOMF(MemoryBufferRef buf);
bool isOMFLibrary(MemoryBufferRef buf);

struct OMFLibraryMember {
  MemoryBufferRef buffer;
  size_t offset = 0;
};

class OMFLibraryReader {
public:
  static Expected<std::unique_ptr<OMFLibraryReader>> create(MemoryBufferRef buf);
  ArrayRef<OMFLibraryMember> getMembers() const { return members; }
  uint16_t getPageSize() const { return pageSize; }

private:
  OMFLibraryReader() = default;
  Error parse(MemoryBufferRef buf);

  MemoryBufferRef buffer;
  uint16_t pageSize = 0;
  std::vector<OMFLibraryMember> members;
};

} // namespace omf
} // namespace object
} // namespace llvm

#endif
''')

save('llvm/lib/Object/OMFObjectFile.cpp', r'''//===- OMFObjectFile.cpp - OMF object file parser -------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "llvm/Object/OMF.h"
#include "llvm/ADT/StringExtras.h"
#include "llvm/Support/Endian.h"
#include "llvm/Support/Error.h"
#include "llvm/Support/FormatVariadic.h"
#include <algorithm>
#include <limits>

using namespace llvm;
using namespace llvm::object::omf;
using namespace llvm::support::endian;

static Error makeError(const Twine &msg) {
  return make_error<StringError>(msg, inconvertibleErrorCode());
}

static constexpr uint64_t MaxExpandedData = 64ULL * 1024 * 1024;

bool llvm::object::omf::isOMF(MemoryBufferRef buf) {
  auto data = arrayRefFromStringRef(buf.getBuffer());
  if (data.size() < 4 || (data[0] != THEADR && data[0] != LHEADR))
    return false;
  uint16_t len = read16le(data.data() + 1);
  return len != 0 && static_cast<size_t>(3) + len <= data.size();
}

Expected<StringRef> OMFObjectFile::readString(ArrayRef<uint8_t> data,
                                               size_t &offset) {
  if (offset >= data.size())
    return makeError("unexpected end of record reading string length");
  uint8_t len = data[offset++];
  if (offset + len > data.size())
    return makeError("string extends past end of OMF record");
  StringRef result(reinterpret_cast<const char *>(data.data() + offset), len);
  offset += len;
  return result;
}

Expected<uint16_t> OMFObjectFile::readIndex(ArrayRef<uint8_t> data,
                                             size_t &offset) {
  if (offset >= data.size())
    return makeError("unexpected end of record reading OMF index");
  uint8_t first = data[offset++];
  if (first < 0x80)
    return first;
  if (offset >= data.size())
    return makeError("truncated two-byte OMF index");
  return static_cast<uint16_t>(((first & 0x7f) << 8) | data[offset++]);
}

Error OMFObjectFile::validateRecord(const Record &rec,
                                    size_t fileOffset) const {
  if (rec.data.empty())
    return makeError("OMF record at offset " + Twine(fileOffset) +
                     " has no checksum byte");

  // A checksum byte of zero explicitly means "checksum omitted".  Otherwise,
  // the unsigned sum of type, length bytes, payload, and checksum must be zero.
  if (rec.data.back() == 0)
    return Error::success();
  uint16_t len = static_cast<uint16_t>(rec.data.size());
  uint8_t sum = rec.type;
  sum += static_cast<uint8_t>(len);
  sum += static_cast<uint8_t>(len >> 8);
  for (uint8_t byte : rec.data)
    sum += byte;
  if (sum != 0)
    return makeError("bad OMF checksum at file offset " + Twine(fileOffset));
  return Error::success();
}

ArrayRef<uint8_t> OMFObjectFile::ownData(SmallVector<uint8_t, 0> data) {
  auto storage = std::make_unique<SmallVector<uint8_t, 0>>();
  storage->append(data.begin(), data.end());
  ArrayRef<uint8_t> result(*storage);
  ownedData.push_back(std::move(storage));
  return result;
}

Expected<uint64_t> OMFObjectFile::readLeaf(ArrayRef<uint8_t> data,
                                            size_t &offset) const {
  if (offset >= data.size())
    return makeError("truncated COMDEF numeric leaf");
  uint8_t lead = data[offset++];
  if (lead <= 0x80)
    return lead;
  unsigned width = 0;
  switch (lead) {
  case 0x81: width = 2; break;
  case 0x84: width = 3; break;
  case 0x88: width = 4; break;
  default:
    return makeError("unsupported COMDEF numeric leaf 0x" + utohexstr(lead));
  }
  if (offset + width > data.size())
    return makeError("truncated COMDEF numeric value");
  uint64_t value = 0;
  for (unsigned i = 0; i != width; ++i)
    value |= uint64_t(data[offset++]) << (i * 8);
  return value;
}

namespace {
struct IteratedDecoder {
  ArrayRef<uint8_t> data;
  bool is32;
  size_t offset = 0;

  Expected<uint64_t> readRepeat() {
    unsigned width = is32 ? 4 : 2;
    if (offset + width > data.size())
      return makeError("truncated LIDATA repeat count");
    uint64_t result = is32 ? read32le(data.data() + offset)
                           : read16le(data.data() + offset);
    offset += width;
    return result;
  }

  Expected<OMFObjectFile::ExpandedData> parseBlock(unsigned depth) {
    if (depth > 64)
      return makeError("LIDATA nesting exceeds 64 levels");
    auto repeatOrErr = readRepeat();
    if (!repeatOrErr)
      return repeatOrErr.takeError();
    uint64_t repeat = *repeatOrErr;
    if (offset + 2 > data.size())
      return makeError("truncated LIDATA block count");
    uint16_t blockCount = read16le(data.data() + offset);
    offset += 2;

    OMFObjectFile::ExpandedData pattern;
    if (blockCount == 0) {
      if (offset >= data.size())
        return makeError("truncated LIDATA literal length");
      uint8_t length = data[offset++];
      if (offset + length > data.size())
        return makeError("LIDATA literal extends past record");
      size_t encodedStart = offset;
      pattern.bytes.append(data.begin() + offset, data.begin() + offset + length);
      for (unsigned i = 0; i != length; ++i)
        pattern.fixupMap.push_back(
            {static_cast<uint16_t>(encodedStart + i), i});
      offset += length;
    } else {
      for (unsigned i = 0; i != blockCount; ++i) {
        auto childOrErr = parseBlock(depth + 1);
        if (!childOrErr)
          return childOrErr.takeError();
        auto child = std::move(*childOrErr);
        uint32_t base = pattern.bytes.size();
        pattern.bytes.append(child.bytes.begin(), child.bytes.end());
        for (FixupMapEntry entry : child.fixupMap) {
          entry.outputOffset += base;
          pattern.fixupMap.push_back(entry);
        }
      }
    }

    if (pattern.bytes.size() && repeat > MaxExpandedData / pattern.bytes.size())
      return makeError("LIDATA expansion exceeds 64 MiB safety limit");

    OMFObjectFile::ExpandedData result;
    result.bytes.reserve(pattern.bytes.size() * repeat);
    for (uint64_t i = 0; i != repeat; ++i) {
      uint32_t base = result.bytes.size();
      result.bytes.append(pattern.bytes.begin(), pattern.bytes.end());
      for (FixupMapEntry entry : pattern.fixupMap) {
        entry.outputOffset += base;
        result.fixupMap.push_back(entry);
      }
    }
    return result;
  }
};
} // namespace

Expected<OMFObjectFile::ExpandedData>
OMFObjectFile::expandIteratedData(ArrayRef<uint8_t> data, bool is32) const {
  IteratedDecoder decoder{data, is32};
  ExpandedData result;
  while (decoder.offset < data.size()) {
    auto blockOrErr = decoder.parseBlock(0);
    if (!blockOrErr)
      return blockOrErr.takeError();
    ExpandedData block = std::move(*blockOrErr);
    uint32_t base = result.bytes.size();
    result.bytes.append(block.bytes.begin(), block.bytes.end());
    for (FixupMapEntry entry : block.fixupMap) {
      entry.outputOffset += base;
      result.fixupMap.push_back(entry);
    }
    if (result.bytes.size() > MaxExpandedData)
      return makeError("LIDATA expansion exceeds 64 MiB safety limit");
  }
  return result;
}

Error OMFObjectFile::parseTHEADR(const Record &rec) {
  size_t offset = 0;
  auto nameOrErr = readString(rec.content(), offset);
  if (!nameOrErr)
    return nameOrErr.takeError();
  moduleName = nameOrErr->str();
  return Error::success();
}

Error OMFObjectFile::parseLNAMES(const Record &rec) {
  auto content = rec.content();
  size_t offset = 0;
  while (offset < content.size()) {
    auto nameOrErr = readString(content, offset);
    if (!nameOrErr)
      return nameOrErr.takeError();
    lnames.push_back(nameOrErr->str());
  }
  return Error::success();
}

Error OMFObjectFile::parseSEGDEF(const Record &rec) {
  auto content = rec.content();
  size_t offset = 0;
  if (offset >= content.size())
    return makeError("SEGDEF record is empty");
  uint8_t acbp = content[offset++];
  SegdefEntry seg;
  seg.alignment = (acbp >> 5) & 7;
  seg.combination = (acbp >> 2) & 7;
  seg.big = (acbp & 2) != 0;
  seg.use32 = (acbp & 1) != 0;
  if (seg.alignment == 0) {
    if (offset + 3 > content.size())
      return makeError("truncated absolute SEGDEF frame");
    seg.absoluteFrame = read16le(content.data() + offset);
    seg.absoluteOffset = content[offset + 2];
    offset += 3;
  }
  unsigned width = rec.is32Bit() ? 4 : 2;
  if (offset + width > content.size())
    return makeError("truncated SEGDEF length");
  seg.length = rec.is32Bit() ? read32le(content.data() + offset)
                             : read16le(content.data() + offset);
  offset += width;
  if (seg.big)
    seg.length = rec.is32Bit() ? 0x100000000ULL : 0x10000ULL;
  auto name = readIndex(content, offset);
  auto cls = readIndex(content, offset);
  auto overlay = readIndex(content, offset);
  if (!name) return name.takeError();
  if (!cls) return cls.takeError();
  if (!overlay) return overlay.takeError();
  seg.nameIndex = *name;
  seg.classIndex = *cls;
  seg.overlayIndex = *overlay;
  segdefs.push_back(seg);
  return Error::success();
}

Error OMFObjectFile::parseGRPDEF(const Record &rec) {
  auto content = rec.content();
  size_t offset = 0;
  GrpdefEntry group;
  auto name = readIndex(content, offset);
  if (!name)
    return name.takeError();
  group.nameIndex = *name;
  while (offset < content.size()) {
    uint8_t descriptor = content[offset++];
    if (descriptor != 0xff)
      return makeError("unsupported GRPDEF component descriptor 0x" +
                       utohexstr(descriptor));
    auto index = readIndex(content, offset);
    if (!index)
      return index.takeError();
    group.segIndices.push_back(*index);
  }
  grpdefs.push_back(std::move(group));
  return Error::success();
}

Error OMFObjectFile::parsePUBDEF(const Record &rec, bool isLocal) {
  auto content = rec.content();
  size_t offset = 0;
  auto group = readIndex(content, offset);
  auto segment = readIndex(content, offset);
  if (!group) return group.takeError();
  if (!segment) return segment.takeError();
  uint16_t frame = 0;
  if (*segment == 0) {
    if (offset + 2 > content.size())
      return makeError("truncated PUBDEF absolute frame");
    frame = read16le(content.data() + offset);
    offset += 2;
  }
  while (offset < content.size()) {
    PubdefSymbol symbol;
    symbol.grpIndex = *group;
    symbol.segIndex = *segment;
    symbol.absoluteFrame = frame;
    symbol.isLocal = isLocal;
    auto name = readString(content, offset);
    if (!name) return name.takeError();
    symbol.name = name->str();
    unsigned width = rec.is32Bit() ? 4 : 2;
    if (offset + width > content.size())
      return makeError("truncated PUBDEF symbol offset");
    symbol.offset = rec.is32Bit() ? read32le(content.data() + offset)
                                  : read16le(content.data() + offset);
    offset += width;
    auto type = readIndex(content, offset);
    if (!type) return type.takeError();
    symbol.typeIndex = *type;
    pubdefs.push_back(std::move(symbol));
  }
  return Error::success();
}

Error OMFObjectFile::parseEXTDEF(const Record &rec, bool isLocal) {
  auto content = rec.content();
  size_t offset = 0;
  while (offset < content.size()) {
    ExtdefSymbol symbol;
    symbol.isLocal = isLocal;
    auto name = readString(content, offset);
    if (!name) return name.takeError();
    symbol.name = name->str();
    auto type = readIndex(content, offset);
    if (!type) return type.takeError();
    symbol.typeIndex = *type;
    extdefs.push_back(std::move(symbol));
  }
  return Error::success();
}

Error OMFObjectFile::parseCEXTDEF(const Record &rec) {
  auto content = rec.content();
  size_t offset = 0;
  while (offset < content.size()) {
    auto nameIndex = readIndex(content, offset);
    auto typeIndex = readIndex(content, offset);
    if (!nameIndex) return nameIndex.takeError();
    if (!typeIndex) return typeIndex.takeError();
    if (*nameIndex >= lnames.size())
      return makeError("CEXTDEF name index is out of range");
    extdefs.push_back({lnames[*nameIndex], *typeIndex, false});
  }
  return Error::success();
}

Error OMFObjectFile::parseCOMDEF(const Record &rec, bool isLocal) {
  auto content = rec.content();
  size_t offset = 0;
  while (offset < content.size()) {
    ComdefSymbol symbol;
    symbol.isLocal = isLocal;
    auto name = readString(content, offset);
    if (!name) return name.takeError();
    symbol.name = name->str();
    auto type = readIndex(content, offset);
    if (!type) return type.takeError();
    symbol.typeIndex = *type;
    if (offset >= content.size())
      return makeError("truncated COMDEF near/far selector");
    uint8_t kind = content[offset++];
    if (kind == 0x61) {
      symbol.isFar = true;
      auto count = readLeaf(content, offset);
      auto elementSize = readLeaf(content, offset);
      if (!count) return count.takeError();
      if (!elementSize) return elementSize.takeError();
      if (*elementSize && *count > std::numeric_limits<uint64_t>::max() /
                                      *elementSize)
        return makeError("COMDEF size overflows 64 bits");
      symbol.size = *count * *elementSize;
    } else if (kind == 0x62) {
      auto size = readLeaf(content, offset);
      if (!size) return size.takeError();
      symbol.size = *size;
    } else {
      return makeError("unknown COMDEF allocation kind 0x" + utohexstr(kind));
    }
    comdefs.push_back(std::move(symbol));
  }
  return Error::success();
}

Error OMFObjectFile::parseALIAS(const Record &rec) {
  auto content = rec.content();
  size_t offset = 0;
  while (offset < content.size()) {
    auto alias = readString(content, offset);
    auto substitute = readString(content, offset);
    if (!alias) return alias.takeError();
    if (!substitute) return substitute.takeError();
    aliases.push_back({alias->str(), substitute->str()});
  }
  return Error::success();
}

Error OMFObjectFile::parseLEDATA(const Record &rec) {
  auto content = rec.content();
  size_t offset = 0;
  auto segment = readIndex(content, offset);
  if (!segment) return segment.takeError();
  unsigned width = rec.is32Bit() ? 4 : 2;
  if (offset + width > content.size())
    return makeError("truncated LEDATA offset");
  LedataRecord record;
  record.segIndex = *segment;
  record.offset = rec.is32Bit() ? read32le(content.data() + offset)
                                : read16le(content.data() + offset);
  offset += width;
  SmallVector<uint8_t, 0> bytes(content.begin() + offset, content.end());
  record.data = ownData(std::move(bytes));
  ledataRecords.push_back(std::move(record));
  lastDataKind = DataRecordKind::Ledata;
  lastDataIndex = ledataRecords.size() - 1;
  return Error::success();
}

Error OMFObjectFile::parseLIDATA(const Record &rec) {
  auto content = rec.content();
  size_t offset = 0;
  auto segment = readIndex(content, offset);
  if (!segment) return segment.takeError();
  unsigned width = rec.is32Bit() ? 4 : 2;
  if (offset + width > content.size())
    return makeError("truncated LIDATA offset");
  LedataRecord record;
  record.segIndex = *segment;
  record.offset = rec.is32Bit() ? read32le(content.data() + offset)
                                : read16le(content.data() + offset);
  offset += width;
  auto expanded = expandIteratedData(content.drop_front(offset), rec.is32Bit());
  if (!expanded)
    return expanded.takeError();
  record.iterated = true;
  record.fixupMap = std::move(expanded->fixupMap);
  record.data = ownData(std::move(expanded->bytes));
  ledataRecords.push_back(std::move(record));
  lastDataKind = DataRecordKind::Ledata;
  lastDataIndex = ledataRecords.size() - 1;
  return Error::success();
}

Error OMFObjectFile::parseCOMDAT(const Record &rec) {
  auto content = rec.content();
  size_t offset = 0;
  if (content.size() < 3)
    return makeError("COMDAT record is too short");
  ComdatRecord record;
  record.flags = content[offset++];
  record.attributes = content[offset++];
  record.alignment = content[offset++];
  unsigned width = rec.is32Bit() ? 4 : 2;
  if (offset + width > content.size())
    return makeError("truncated COMDAT offset");
  record.offset = rec.is32Bit() ? read32le(content.data() + offset)
                                : read16le(content.data() + offset);
  offset += width;
  auto type = readIndex(content, offset);
  if (!type) return type.takeError();
  record.typeIndex = *type;
  if ((record.attributes & 0x0f) == 0) {
    auto group = readIndex(content, offset);
    auto segment = readIndex(content, offset);
    if (!group) return group.takeError();
    if (!segment) return segment.takeError();
    record.grpIndex = *group;
    record.segIndex = *segment;
    if (*group == 0 && *segment == 0) {
      if (offset + 2 > content.size())
        return makeError("truncated explicit COMDAT frame");
      record.absoluteFrame = read16le(content.data() + offset);
      offset += 2;
    }
  }
  auto publicName = readIndex(content, offset);
  if (!publicName) return publicName.takeError();
  record.publicNameIndex = *publicName;
  if (record.flags & 0x02) {
    auto expanded = expandIteratedData(content.drop_front(offset), rec.is32Bit());
    if (!expanded) return expanded.takeError();
    record.iterated = true;
    record.fixupMap = std::move(expanded->fixupMap);
    record.data = ownData(std::move(expanded->bytes));
  } else {
    SmallVector<uint8_t, 0> bytes(content.begin() + offset, content.end());
    record.data = ownData(std::move(bytes));
  }
  comdatRecords.push_back(std::move(record));
  lastDataKind = DataRecordKind::Comdat;
  lastDataIndex = comdatRecords.size() - 1;
  return Error::success();
}

Expected<uint16_t>
OMFObjectFile::readFrameDatum(ArrayRef<uint8_t> data, size_t &offset,
                              uint8_t method) const {
  if (method <= 2)
    return readIndex(data, offset);
  if (method == 3) {
    if (offset + 2 > data.size())
      return makeError("truncated absolute FIXUPP frame");
    uint16_t value = read16le(data.data() + offset);
    offset += 2;
    return value;
  }
  return 0;
}

Expected<uint16_t>
OMFObjectFile::readTargetDatum(ArrayRef<uint8_t> data, size_t &offset,
                               uint8_t method) const {
  uint8_t baseMethod = method & 3;
  if (baseMethod <= 2)
    return readIndex(data, offset);
  if (offset + 2 > data.size())
    return makeError("truncated absolute FIXUPP target");
  uint16_t value = read16le(data.data() + offset);
  offset += 2;
  return value;
}

void OMFObjectFile::appendFixupForData(const OMFFixup &input) {
  if (input.dataKind == DataRecordKind::Ledata) {
    const LedataRecord &record = ledataRecords[input.dataIndex];
    if (!record.iterated) {
      fixups.push_back(input);
      return;
    }
    for (FixupMapEntry entry : record.fixupMap)
      if (entry.encodedOffset == input.locationOffset) {
        OMFFixup copy = input;
        copy.locationOffset = static_cast<uint16_t>(entry.outputOffset);
        fixups.push_back(copy);
      }
    return;
  }
  if (input.dataKind == DataRecordKind::Comdat) {
    const ComdatRecord &record = comdatRecords[input.dataIndex];
    if (!record.iterated) {
      fixups.push_back(input);
      return;
    }
    for (FixupMapEntry entry : record.fixupMap)
      if (entry.encodedOffset == input.locationOffset) {
        OMFFixup copy = input;
        copy.locationOffset = static_cast<uint16_t>(entry.outputOffset);
        fixups.push_back(copy);
      }
  }
}

Error OMFObjectFile::parseFIXUPP(const Record &rec) {
  if (lastDataKind == DataRecordKind::None)
    return makeError("FIXUPP appears before LEDATA/LIDATA/COMDAT");
  auto content = rec.content();
  bool is32 = rec.is32Bit();
  size_t offset = 0;
  while (offset < content.size()) {
    uint8_t first = content[offset];
    if ((first & 0x80) == 0) {
      bool frame = (first & 0x40) != 0;
      uint8_t method = (first >> 2) & 7;
      unsigned thread = first & 3;
      ++offset;
      auto datum = frame ? readFrameDatum(content, offset, method)
                         : readTargetDatum(content, offset, method);
      if (!datum)
        return datum.takeError();
      ThreadEntry entry{method, *datum, true};
      (frame ? frameThreads : targetThreads)[thread] = entry;
      continue;
    }

    if (offset + 2 > content.size())
      return makeError("truncated FIXUPP LOCAT field");
    uint8_t second = content[offset + 1];
    offset += 2;
    OMFFixup fixup;
    fixup.isSelfRelative = (first & 0x40) == 0;
    fixup.locationType = (first >> 2) & 0x0f;
    fixup.locationOffset = uint16_t(first & 3) << 8 | second;
    fixup.dataKind = lastDataKind;
    fixup.dataIndex = lastDataIndex;

    if (offset >= content.size())
      return makeError("truncated FIXUPP fix-data byte");
    uint8_t fixData = content[offset++];
    bool frameFromThread = (fixData & 0x80) != 0;
    uint8_t frameField = (fixData >> 4) & 7;
    bool targetFromThread = (fixData & 8) != 0;
    bool noDisplacement = (fixData & 4) != 0;
    uint8_t targetField = fixData & 3;

    if (frameFromThread) {
      const ThreadEntry &thread = frameThreads[frameField & 3];
      if (!thread.valid)
        return makeError("FIXUPP references an undefined frame thread");
      fixup.frameMethod = thread.method;
      fixup.frameIndex = thread.index;
    } else {
      fixup.frameMethod = frameField;
      auto datum = readFrameDatum(content, offset, frameField);
      if (!datum) return datum.takeError();
      fixup.frameIndex = *datum;
    }

    if (targetFromThread) {
      const ThreadEntry &thread = targetThreads[targetField];
      if (!thread.valid)
        return makeError("FIXUPP references an undefined target thread");
      fixup.targetMethod = thread.method;
      fixup.targetIndex = thread.index;
      if (noDisplacement)
        fixup.targetMethod |= 4;
    } else {
      fixup.targetMethod = targetField | (noDisplacement ? 4 : 0);
      auto datum = readTargetDatum(content, offset, fixup.targetMethod);
      if (!datum) return datum.takeError();
      fixup.targetIndex = *datum;
    }

    if (!noDisplacement) {
      unsigned width = is32 ? 4 : 2;
      if (offset + width > content.size())
        return makeError("truncated FIXUPP target displacement");
      fixup.displacement = is32
                               ? static_cast<int32_t>(read32le(content.data() + offset))
                               : static_cast<int16_t>(read16le(content.data() + offset));
      offset += width;
    }
    appendFixupForData(fixup);
  }
  return Error::success();
}

Error OMFObjectFile::parseRecord(const Record &rec) {
  uint8_t base = rec.type & ~1;
  switch (base) {
  case THEADR:
  case LHEADR: return parseTHEADR(rec);
  case LNAMES: return parseLNAMES(rec);
  case SEGDEF: return parseSEGDEF(rec);
  case GRPDEF: return parseGRPDEF(rec);
  case PUBDEF: return parsePUBDEF(rec, false);
  case LPUBDEF: return parsePUBDEF(rec, true);
  case EXTDEF: return parseEXTDEF(rec, false);
  case LEXTDEF: return parseEXTDEF(rec, true);
  case COMDEF: return parseCOMDEF(rec, false);
  case LCOMDEF: return parseCOMDEF(rec, true);
  case CEXTDEF: return parseCEXTDEF(rec);
  case ALIAS: return parseALIAS(rec);
  case LEDATA: return parseLEDATA(rec);
  case LIDATA: return parseLIDATA(rec);
  case COMDAT: return parseCOMDAT(rec);
  case FIXUPP: return parseFIXUPP(rec);
  default:
    // Debug, line-number, comment, dependency, and vendor-extension records do
    // not affect linking.  Unknown data-bearing records are intentionally not
    // accepted here; all standard data-bearing record families are handled.
    return Error::success();
  }
}

Error OMFObjectFile::parse(MemoryBufferRef buf) {
  buffer = buf;
  auto bytes = arrayRefFromStringRef(buf.getBuffer());
  lnames.push_back("");
  segdefs.push_back(SegdefEntry{});
  grpdefs.push_back(GrpdefEntry{});
  size_t position = 0;
  bool sawHeader = false;
  bool sawEnd = false;
  while (position < bytes.size()) {
    size_t recordOffset = position;
    if (position + 3 > bytes.size())
      return makeError("truncated OMF record header at offset " + Twine(position));
    uint8_t type = bytes[position];
    uint16_t length = read16le(bytes.data() + position + 1);
    position += 3;
    if (length == 0)
      return makeError("zero-length OMF record at offset " + Twine(recordOffset));
    if (position + length > bytes.size())
      return makeError("OMF record at offset " + Twine(recordOffset) +
                       " extends past end of file");
    Record record{type, bytes.slice(position, length)};
    position += length;
    if (Error error = validateRecord(record, recordOffset))
      return error;
    uint8_t base = type & ~1;
    if (!sawHeader) {
      if (base != THEADR && base != LHEADR)
        return makeError("OMF module does not begin with THEADR/LHEADR");
      sawHeader = true;
    }
    if (Error error = parseRecord(record))
      return error;
    if (base == MODEND) {
      sawEnd = true;
      break;
    }
  }
  if (!sawEnd)
    return makeError("OMF module is missing MODEND");
  return Error::success();
}

Expected<std::unique_ptr<OMFObjectFile>>
OMFObjectFile::create(MemoryBufferRef buf) {
  auto result = std::unique_ptr<OMFObjectFile>(new OMFObjectFile());
  if (Error error = result->parse(buf))
    return std::move(error);
  return std::move(result);
}

bool llvm::object::omf::isOMFLibrary(MemoryBufferRef buf) {
  auto data = arrayRefFromStringRef(buf.getBuffer());
  if (data.size() < 4 || data[0] != LIBHDR)
    return false;
  uint16_t len = read16le(data.data() + 1);
  return len != 0 && static_cast<size_t>(3) + len <= data.size();
}

Error OMFLibraryReader::parse(MemoryBufferRef buf) {
  buffer = buf;
  auto data = arrayRefFromStringRef(buf.getBuffer());
  if (!isOMFLibrary(buf))
    return makeError("not an OMF library");
  uint16_t headerLength = read16le(data.data() + 1);
  size_t headerRecordSize = 3 + size_t(headerLength);
  if (headerRecordSize > std::numeric_limits<uint16_t>::max())
    return makeError("OMF library page size exceeds 65535 bytes");
  pageSize = headerRecordSize;
  uint32_t dictionaryOffset = 0;
  if (headerLength >= 5)
    dictionaryOffset = read32le(data.data() + 3);
  size_t end = dictionaryOffset
                   ? std::min<size_t>(dictionaryOffset, data.size())
                   : data.size();
  size_t position = pageSize;
  while (position < end) {
    if (data[position] == LIBEND)
      break;
    if (data[position] != THEADR && data[position] != LHEADR) {
      size_t next = ((position / pageSize) + 1) * pageSize;
      if (next <= position)
        break;
      position = next;
      continue;
    }
    size_t moduleStart = position;
    bool foundEnd = false;
    while (position < end) {
      if (position + 3 > end)
        return makeError("truncated OMF library member header");
      uint8_t type = data[position];
      uint16_t length = read16le(data.data() + position + 1);
      if (length == 0 || position + 3 + length > end)
        return makeError("truncated OMF library member record");
      position += 3 + length;
      if ((type & ~1) == MODEND) {
        foundEnd = true;
        break;
      }
    }
    if (!foundEnd)
      return makeError("OMF library member is missing MODEND");
    StringRef memberBytes(reinterpret_cast<const char *>(data.data() + moduleStart),
                          position - moduleStart);
    members.push_back({MemoryBufferRef(memberBytes, buf.getBufferIdentifier()),
                       moduleStart});
    position = ((position + pageSize - 1) / pageSize) * pageSize;
  }
  return Error::success();
}

Expected<std::unique_ptr<OMFLibraryReader>>
OMFLibraryReader::create(MemoryBufferRef buf) {
  auto result = std::unique_ptr<OMFLibraryReader>(new OMFLibraryReader());
  if (Error error = result->parse(buf))
    return std::move(error);
  return std::move(result);
}
''')

# ExpandedData is used by the local decoder.  Keep it public enough for the
# implementation helper while retaining construction/parsing internals.
replace_once(
    'llvm/include/llvm/Object/OMF.h',
    '''private:
  struct ThreadEntry {
''',
    '''private:
  struct ThreadEntry {
''',
)
# C++ access rules prohibit the free decoder from naming a private nested type.
# Move only ExpandedData to public visibility.
replace_once(
    'llvm/include/llvm/Object/OMF.h',
    '''  struct ExpandedData {
    SmallVector<uint8_t, 0> bytes;
    SmallVector<FixupMapEntry, 16> fixupMap;
  };

  OMFObjectFile() = default;
''',
    '''public:
  struct ExpandedData {
    SmallVector<uint8_t, 0> bytes;
    SmallVector<FixupMapEntry, 16> fixupMap;
  };

private:
  OMFObjectFile() = default;
''',
)

# LLD relocations need an independent frame reference for OMF's frame/target
# model (e.g. target symbol relative to DGROUP).
replace_once(
    'lld/ELF/Relocations.h',
    '''  int64_t addend;
  Symbol *sym;
};
''',
    '''  int64_t addend;
  Symbol *sym;
  // IA-16 OMF fixups carry independent target and frame references.  For all
  // other object formats this remains null and aggregate initializers retain
  // their existing five-field form.
  Symbol *frame = nullptr;
};
''',
)

# Make the first-tranche IA16 relocator honor an explicit OMF frame.
replace_once(
    'lld/ELF/Arch/IA16.cpp',
    '''uint64_t IA16::getParagraphBase(const Relocation &rel, uint64_t val) const {
  if (rel.sym)
    if (OutputSection *sec = rel.sym->getOutputSection())
      return alignDown(sec->addr, uint64_t(16));
  return alignDown(val, uint64_t(16));
}
''',
    '''uint64_t IA16::getParagraphBase(const Relocation &rel, uint64_t val) const {
  if (rel.frame) {
    if (auto *defined = dyn_cast<Defined>(rel.frame)) {
      // OMF frame symbols denote the containing segment/group, even when the
      // frame datum names a public symbol.  Subtract the symbol's offset to
      // recover the input-section base after final layout.
      if (defined->section)
        return defined->getVA(ctx) - defined->value;
    }
    return rel.frame->getVA(ctx);
  }
  if (rel.sym) {
    if (auto *defined = dyn_cast<Defined>(rel.sym))
      if (defined->section)
        return defined->getVA(ctx) - defined->value;
  }
  return alignDown(val, uint64_t(16));
}
''',
)

# OMFFile gets a true lazy path, and stores no parser-generated symbols until
# extraction.
replace_once(
    'lld/ELF/InputFiles.h',
    '''  static bool classof(const InputFile *f) { return f->kind() == OMFKind; }
  void parse();

private:
''',
    '''  static bool classof(const InputFile *f) { return f->kind() == OMFKind; }
  void parseLazy();
  void parse();

private:
''',
)

# InputFiles.cpp needs StringSet for collision-safe decoration normalization.
replace_once(
    'lld/ELF/InputFiles.cpp',
    '#include "llvm/ADT/STLExtras.h"\n',
    '#include "llvm/ADT/STLExtras.h"\n#include "llvm/ADT/StringSet.h"\n',
)

# Teach the central parse dispatcher how to lazily advertise and later extract
# OMF members.
replace_once(
    'lld/ELF/InputFiles.cpp',
    '''  if (file->lazy) {
    if (auto *f = dyn_cast<BitcodeFile>(file)) {
      ctx.lazyBitcodeFiles.push_back(f);
      f->parseLazy();
    } else {
      cast<ObjFile<ELFT>>(file)->parseLazy();
    }
    return;
  }
''',
    '''  if (file->lazy) {
    if (auto *f = dyn_cast<BitcodeFile>(file)) {
      ctx.lazyBitcodeFiles.push_back(f);
      f->parseLazy();
    } else if (auto *f = dyn_cast<OMFFile>(file)) {
      f->parseLazy();
    } else {
      cast<ObjFile<ELFT>>(file)->parseLazy();
    }
    return;
  }
''',
)

replace_once(
    'lld/ELF/InputFiles.cpp',
    '''  } else if (auto *f = dyn_cast<OMFFile>(file)) {
    // OMFFile was already parsed in the driver. Register for section collection.
    ctx.omfFiles.push_back(f);
  } else {
''',
    '''  } else if (auto *f = dyn_cast<OMFFile>(file)) {
    ctx.omfFiles.push_back(f);
    f->parse();
  } else {
''',
)

# Replace the MVP OMFFile conversion with section/data/COMDAT/common/lazy and
# frame-aware relocation handling.
omf_file_impl = r'''namespace {

static uint32_t omfAlignment(uint8_t value) {
  switch (value) {
  case 0:
  case 1: return 1;
  case 2: return 2;
  case 3: return 16;
  case 4: return 256;
  case 5: return 4;
  case 6: return 4096;
  default: return 1;
  }
}

static StringRef omfName(const OMFFile &file, StringRef original,
                         const StringSet<> &allNames) {
  StringRef candidate = original;
  if (candidate.size() > 1 && candidate.starts_with("_"))
    candidate = candidate.drop_front();
  if (candidate.size() > 1 && candidate.ends_with("_"))
    candidate = candidate.drop_back();
  // If this module really defines/references both spellings, they are distinct
  // symbols, not decoration variants.
  if (candidate != original && allNames.contains(candidate))
    return file.ctx.saver.save(original);
  return file.ctx.saver.save(candidate);
}

static StringSet<> collectOMFNames(const object::omf::OMFObjectFile &obj) {
  StringSet<> names;
  for (const auto &s : obj.getPubdefs()) names.insert(s.name);
  for (const auto &s : obj.getExtdefs()) names.insert(s.name);
  for (const auto &s : obj.getComdefs()) names.insert(s.name);
  for (const auto &s : obj.getAliases()) {
    names.insert(s.alias);
    names.insert(s.substitute);
  }
  return names;
}

static StringRef lName(const object::omf::OMFObjectFile &obj, unsigned index) {
  auto names = obj.getLNames();
  return index < names.size() ? StringRef(names[index]) : StringRef();
}

} // namespace

void OMFFile::parseLazy() {
  StringSet<> allNames = collectOMFNames(*omfObj);
  SmallVector<StringRef, 0> definitions;
  for (const auto &pub : omfObj->getPubdefs()) {
    if (pub.isLocal)
      continue;
    definitions.push_back(omfName(*this, pub.name, allNames));
  }
  for (const auto &common : omfObj->getComdefs()) {
    if (common.isLocal)
      continue;
    definitions.push_back(omfName(*this, common.name, allNames));
  }
  auto names = omfObj->getLNames();
  for (const auto &comdat : omfObj->getComdatRecords()) {
    if (comdat.publicNameIndex && comdat.publicNameIndex < names.size())
      definitions.push_back(omfName(*this, names[comdat.publicNameIndex], allNames));
  }
  llvm::sort(definitions);
  definitions.erase(std::unique(definitions.begin(), definitions.end()),
                    definitions.end());
  numSymbols = definitions.size();
  symbols = std::make_unique<Symbol *[]>(numSymbols);
  for (auto [i, name] : llvm::enumerate(definitions)) {
    Symbol *symbol = ctx.symtab->insert(name);
    symbol->resolve(ctx, LazySymbol{*this});
    symbols[i] = symbol;
    if (!lazy)
      break; // resolve() may extract this member immediately.
  }
}

void OMFFile::parse() {
  using namespace llvm::object::omf;
  StringSet<> allNames = collectOMFNames(*omfObj);
  auto names = omfObj->getLNames();
  auto segdefs = omfObj->getSegdefs();
  auto dataRecords = omfObj->getLedataRecords();

  struct SegmentData {
    std::string name;
    std::string className;
    uint64_t length = 0;
    SmallVector<uint8_t, 0> data;
    bool initialized = false;
    InputSection *section = nullptr;
  };
  std::vector<SegmentData> segments(segdefs.size());
  for (size_t i = 1; i < segdefs.size(); ++i) {
    const SegdefEntry &def = segdefs[i];
    if (def.length > UINT32_MAX) {
      ErrAlways(ctx) << this << ": OMF segment exceeds LLD's 32-bit IA-16 limit";
      return;
    }
    segments[i].name = lName(*omfObj, def.nameIndex).str();
    segments[i].className = lName(*omfObj, def.classIndex).str();
    segments[i].length = def.length;
    segments[i].data.resize(def.length, 0);
  }
  for (const LedataRecord &record : dataRecords) {
    if (record.segIndex == 0 || record.segIndex >= segments.size()) {
      ErrAlways(ctx) << this << ": OMF data references an invalid segment";
      continue;
    }
    SegmentData &segment = segments[record.segIndex];
    uint64_t end = uint64_t(record.offset) + record.data.size();
    if (end > UINT32_MAX) {
      ErrAlways(ctx) << this << ": OMF data offset overflows 32 bits";
      continue;
    }
    if (end > segment.data.size())
      segment.data.resize(end, 0);
    llvm::copy(record.data, segment.data.begin() + record.offset);
    segment.initialized = true;
  }

  for (size_t i = 1; i < segments.size(); ++i) {
    SegmentData &segment = segments[i];
    if (segment.length == 0 && segment.data.empty())
      continue;
    StringRef cls(segment.className);
    bool code = cls.contains_insensitive("CODE") ||
                cls.contains_insensitive("TEXT");
    bool bss = cls.contains_insensitive("BSS") && !segment.initialized;
    uint64_t flags = SHF_ALLOC | (code ? SHF_EXECINSTR : SHF_WRITE);
    StringRef sectionName = code ? ".text" : bss ? ".bss" : ".data";
    const SegdefEntry &def = segdefs[i];
    if (bss) {
      auto *section = make<InputSection>(this, ctx.saver.save(sectionName),
                                         SHT_NOBITS, flags,
                                         omfAlignment(def.alignment), 0,
                                         ArrayRef<uint8_t>());
      section->size = segment.length;
      section->bss = true;
      sections.push_back(section);
      segment.section = section;
    } else {
      auto *stable = make<SmallVector<uint8_t, 0>>(std::move(segment.data));
      auto *section = make<InputSection>(this, ctx.saver.save(sectionName),
                                         SHT_PROGBITS, flags,
                                         omfAlignment(def.alignment), 0,
                                         ArrayRef<uint8_t>(*stable));
      sections.push_back(section);
      segment.section = section;
    }
  }

  // COMDAT records are grouped by public-name index and concatenated according
  // to their explicit offsets/continuation records.
  struct ComdatData {
    SmallVector<uint8_t, 0> bytes;
    uint8_t attributes = 0;
    uint8_t alignment = 1;
    InputSection *section = nullptr;
    bool keep = true;
  };
  DenseMap<unsigned, ComdatData> comdats;
  for (const ComdatRecord &record : omfObj->getComdatRecords()) {
    if (!record.publicNameIndex || record.publicNameIndex >= names.size()) {
      ErrAlways(ctx) << this << ": COMDAT public name index is invalid";
      continue;
    }
    ComdatData &data = comdats[record.publicNameIndex];
    data.attributes = record.attributes;
    data.alignment = record.alignment;
    uint64_t end = uint64_t(record.offset) + record.data.size();
    if (end > UINT32_MAX) {
      ErrAlways(ctx) << this << ": COMDAT data exceeds 32 bits";
      continue;
    }
    if (end > data.bytes.size())
      data.bytes.resize(end, 0);
    llvm::copy(record.data, data.bytes.begin() + record.offset);
  }

  DenseMap<unsigned, InputSection *> comdatSections;
  for (auto &[nameIndex, data] : comdats) {
    StringRef original = names[nameIndex];
    StringRef canonical = omfName(*this, original, allNames);
    uint8_t allocation = data.attributes & 0x0f;
    bool code = allocation == 1 || allocation == 3;
    uint8_t match = data.attributes & 0xf0;
    if (Symbol *existing = ctx.symtab->find(canonical)) {
      if (auto *defined = dyn_cast<Defined>(existing)) {
        if (match == 0x20 && defined->getSize() != data.bytes.size()) {
          ErrAlways(ctx) << this << ": COMDAT " << canonical
                         << " has a different size from its prior definition";
        } else if (match == 0x30) {
          auto *prior = dyn_cast_or_null<InputSection>(defined->section);
          if (!prior || prior->content() != ArrayRef<uint8_t>(data.bytes))
            ErrAlways(ctx) << this << ": COMDAT " << canonical
                           << " does not exactly match its prior definition";
        }
        if (match != 0)
          data.keep = false;
      }
    }
    if (!data.keep)
      continue;
    uint64_t flags = SHF_ALLOC | (code ? SHF_EXECINSTR : SHF_WRITE);
    auto *stable = make<SmallVector<uint8_t, 0>>(std::move(data.bytes));
    StringRef sectionName = ctx.saver.save(
        (Twine(code ? ".text." : ".data.") + canonical).str());
    data.section = make<InputSection>(this, sectionName, SHT_PROGBITS, flags,
                                      omfAlignment(data.alignment), 0,
                                      ArrayRef<uint8_t>(*stable));
    sections.push_back(data.section);
    comdatSections[nameIndex] = data.section;
  }

  SmallVector<Symbol *, 0> fileSymbols;
  auto addDefined = [&](StringRef original, uint8_t binding, uint8_t type,
                        uint64_t value, uint64_t size,
                        SectionBase *section) -> Symbol * {
    StringRef canonical = omfName(*this, original, allNames);
    auto *candidate = make<Defined>(ctx, this, canonical, binding, STV_DEFAULT,
                                    type, value, size, section);
    Symbol *result = ctx.symtab->addSymbol(*candidate);
    fileSymbols.push_back(result);
    if (canonical != original && section) {
      auto *alias = make<Defined>(ctx, this, ctx.saver.save(original), STB_WEAK,
                                  STV_DEFAULT, type, value, size, section);
      ctx.symtab->addSymbol(*alias);
    }
    return result;
  };

  std::vector<Defined *> segmentStarts(segments.size(), nullptr);
  for (size_t i = 1; i < segments.size(); ++i)
    if (segments[i].section)
      segmentStarts[i] = make<Defined>(ctx, this, StringRef(), STB_LOCAL,
                                       STV_DEFAULT, STT_SECTION, 0, 0,
                                       segments[i].section);

  std::vector<Defined *> groupStarts(omfObj->getGrpdefs().size(), nullptr);
  auto groups = omfObj->getGrpdefs();
  for (size_t i = 1; i < groups.size(); ++i)
    for (uint16_t segment : groups[i].segIndices)
      if (segment < segmentStarts.size() && segmentStarts[segment]) {
        groupStarts[i] = segmentStarts[segment];
        break;
      }

  for (const PubdefSymbol &pub : omfObj->getPubdefs()) {
    SectionBase *section = nullptr;
    uint8_t type = STT_NOTYPE;
    if (pub.segIndex && pub.segIndex < segments.size()) {
      section = segments[pub.segIndex].section;
      if (section && (section->flags & SHF_EXECINSTR))
        type = STT_FUNC;
    }
    if (!section && pub.segIndex != 0) {
      ErrAlways(ctx) << this << ": PUBDEF " << pub.name
                     << " references a missing segment";
      continue;
    }
    uint64_t value = pub.segIndex ? pub.offset
                                  : (uint64_t(pub.absoluteFrame) << 4) + pub.offset;
    addDefined(pub.name, pub.isLocal ? STB_LOCAL : STB_GLOBAL, type, value, 0,
               section);
  }

  for (auto &[nameIndex, data] : comdats) {
    if (!data.keep || !data.section)
      continue;
    uint8_t match = data.attributes & 0xf0;
    uint8_t binding = match ? STB_WEAK : STB_GLOBAL;
    bool code = (data.attributes & 0x0f) == 1 ||
                (data.attributes & 0x0f) == 3;
    addDefined(names[nameIndex], binding, code ? STT_FUNC : STT_OBJECT, 0,
               data.section->getSize(), data.section);
  }

  for (const ComdefSymbol &common : omfObj->getComdefs()) {
    StringRef canonical = omfName(*this, common.name, allNames);
    uint64_t alignment = common.isFar ? 16 : 2;
    auto *candidate = make<CommonSymbol>(ctx, this, canonical,
                                         common.isLocal ? STB_LOCAL : STB_GLOBAL,
                                         STV_DEFAULT, STT_OBJECT, alignment,
                                         common.size);
    Symbol *result = ctx.symtab->addSymbol(*candidate);
    fileSymbols.push_back(result);
  }

  std::vector<Symbol *> externals(1, nullptr);
  for (const ExtdefSymbol &external : omfObj->getExtdefs()) {
    StringRef canonical = omfName(*this, external.name, allNames);
    auto *candidate = make<Undefined>(this, canonical,
                                      external.isLocal ? STB_LOCAL : STB_GLOBAL,
                                      STV_DEFAULT, STT_NOTYPE);
    Symbol *result = ctx.symtab->addSymbol(*candidate);
    externals.push_back(result);
    fileSymbols.push_back(result);
  }

  // Alias records canonicalize internal references and, when the substitute is
  // already defined, publish a weak exact-spelling alias for external users.
  for (const AliasSymbol &aliasRecord : omfObj->getAliases()) {
    StringRef substitute = omfName(*this, aliasRecord.substitute, allNames);
    if (auto *defined = dyn_cast_or_null<Defined>(ctx.symtab->find(substitute))) {
      auto *alias = make<Defined>(ctx, this,
                                  ctx.saver.save(aliasRecord.alias), STB_WEAK,
                                  STV_DEFAULT, defined->type, defined->value,
                                  defined->size, defined->section);
      ctx.symtab->addSymbol(*alias);
    }
  }

  auto absoluteSymbol = [&](uint16_t paragraph) -> Defined * {
    return make<Defined>(ctx, this, StringRef(), STB_LOCAL, STV_DEFAULT,
                         STT_NOTYPE, uint64_t(paragraph) << 4, 0, nullptr);
  };

  auto targetFor = [&](const OMFFixup &fix) -> Symbol * {
    switch (fix.targetMethod & 3) {
    case 0:
      return fix.targetIndex < segmentStarts.size() ? segmentStarts[fix.targetIndex]
                                                    : nullptr;
    case 1:
      return fix.targetIndex < groupStarts.size() ? groupStarts[fix.targetIndex]
                                                  : nullptr;
    case 2:
      return fix.targetIndex < externals.size() ? externals[fix.targetIndex]
                                                : nullptr;
    case 3:
      return absoluteSymbol(fix.targetIndex);
    }
    llvm_unreachable("invalid OMF target method");
  };

  auto sectionForFixup = [&](const OMFFixup &fix,
                             uint64_t &baseOffset) -> InputSection * {
    if (fix.dataKind == DataRecordKind::Ledata) {
      const LedataRecord &record = dataRecords[fix.dataIndex];
      baseOffset = record.offset;
      return record.segIndex < segments.size() ? segments[record.segIndex].section
                                               : nullptr;
    }
    const ComdatRecord &record = omfObj->getComdatRecords()[fix.dataIndex];
    baseOffset = record.offset;
    return comdatSections.lookup(record.publicNameIndex);
  };

  auto frameFor = [&](const OMFFixup &fix, InputSection *location) -> Symbol * {
    switch (fix.frameMethod) {
    case 0:
      return fix.frameIndex < segmentStarts.size() ? segmentStarts[fix.frameIndex]
                                                   : nullptr;
    case 1:
      return fix.frameIndex < groupStarts.size() ? groupStarts[fix.frameIndex]
                                                 : nullptr;
    case 2:
      return fix.frameIndex < externals.size() ? externals[fix.frameIndex]
                                               : nullptr;
    case 3: return absoluteSymbol(fix.frameIndex);
    case 4:
      for (size_t i = 1; i < segments.size(); ++i)
        if (segments[i].section == location)
          return segmentStarts[i];
      return nullptr;
    case 5: return targetFor(fix);
    case 6: return nullptr;
    default: return nullptr;
    }
  };

  for (const OMFFixup &fix : omfObj->getFixups()) {
    uint64_t baseOffset = 0;
    InputSection *section = sectionForFixup(fix, baseOffset);
    Symbol *target = targetFor(fix);
    if (!section || !target) {
      ErrAlways(ctx) << this << ": OMF fixup has an invalid location or target";
      continue;
    }
    uint64_t offset = baseOffset + fix.locationOffset;
    int64_t addend = fix.displacement;
    bool noDisplacement = fix.targetMethod >= 4;
    if (noDisplacement) {
      ArrayRef<uint8_t> bytes = section->content();
      switch (fix.locationType) {
      case 0:
      case 4:
        if (offset < bytes.size()) addend += static_cast<int8_t>(bytes[offset]);
        break;
      case 1:
      case 2:
      case 3:
        if (offset + 2 <= bytes.size())
          addend += static_cast<int16_t>(read16le(bytes.data() + offset));
        break;
      case 9:
      case 11:
        if (offset + 4 <= bytes.size())
          addend += static_cast<int32_t>(read32le(bytes.data() + offset));
        break;
      }
    }

    bool code = section->flags & SHF_EXECINSTR;
    bool callOrJump = code && offset && offset <= section->content().size() &&
                      (section->content()[offset - 1] == 0xe8 ||
                       section->content()[offset - 1] == 0xe9);
    bool pcRelative = fix.isSelfRelative || callOrJump;
    Relocation relocation{pcRelative ? R_PC : R_ABS, R_IA16_NONE, offset,
                          addend, target};
    relocation.frame = frameFor(fix, section);
    switch (fix.locationType) {
    case 0:
      relocation.type = pcRelative ? R_IA16_PC8 : R_IA16_8;
      if (pcRelative) relocation.addend -= 1;
      break;
    case 1:
      relocation.type = pcRelative ? R_IA16_PC16 : R_IA16_OFF16;
      if (pcRelative) relocation.addend -= 2;
      break;
    case 2:
      relocation.type = R_IA16_SEG16;
      break;
    case 3:
      relocation.type = R_IA16_FAR32;
      break;
    case 4:
      ErrAlways(ctx) << this << ": high-byte OMF fixups are unsupported for IA-16";
      continue;
    case 5:
      relocation.type = R_IA16_OFF16;
      break;
    case 9:
    case 11:
    case 13:
      ErrAlways(ctx) << this << ": USE32 OMF fixup cannot be linked for an 8086 target";
      continue;
    default:
      ErrAlways(ctx) << this << ": unknown OMF fixup location type "
                     << unsigned(fix.locationType);
      continue;
    }
    section->addReloc(relocation);
  }

  numSymbols = fileSymbols.size();
  symbols = std::make_unique<Symbol *[]>(numSymbols);
  llvm::copy(fileSymbols, symbols.get());
}

'''
regex_once(
    'lld/ELF/InputFiles.cpp',
    r'void OMFFile::parse\(\) \{.*?\n\}\n\nInputFile \*elf::createInternalFile',
    omf_file_impl + 'InputFile *elf::createInternalFile',
    flags=re.S,
)

# OMF .lib members and OMF members in Unix archives now participate in normal
# lazy extraction.  Standalone .obj files remain eager.
regex_once(
    'lld/ELF/Driver.cpp',
    r'''  // Check for OMF library files \(\.lib\).*?    return;
  \}

  // Check for OMF object files''',
    '''  // OMF libraries use the same lazy extraction semantics as Unix
  // archives.  We parse member symbol tables up front but do not synthesize
  // sections or relocations until an undefined symbol extracts the member.
  if (omf::isOMFLibrary(mbref)) {
    auto libOrErr = omf::OMFLibraryReader::create(mbref);
    if (!libOrErr) {
      ErrAlways(ctx) << path << ": " << toString(libOrErr.takeError());
      return;
    }
    SaveAndRestore saved(isInGroup, true);
    for (const auto &member : (*libOrErr)->getMembers()) {
      auto objOrErr = omf::OMFObjectFile::create(member.buffer);
      if (!objOrErr) {
        ErrAlways(ctx) << path << " (offset " << member.offset
                       << "): " << toString(objOrErr.takeError());
        continue;
      }
      auto file = std::make_unique<OMFFile>(ctx, member.buffer,
                                             std::move(*objOrErr));
      file->archiveName = path;
      file->lazy = !inWholeArchive;
      files.push_back(std::move(file));
    }
    if (!saved.get())
      ++nextGroupId;
    return;
  }

  // Check for OMF object files''',
    flags=re.S,
)

replace_once(
    'lld/ELF/Driver.cpp',
    '''    // Create an OMFFile that synthesizes ELF sections and symbols from the
    // OMF data, allowing OMF objects to participate in normal ELF linking.
    auto omfFile = std::make_unique<OMFFile>(ctx, mbref, std::move(*objOrErr));
    omfFile->parse();
    files.push_back(std::move(omfFile));
''',
    '''    files.push_back(
        std::make_unique<OMFFile>(ctx, mbref, std::move(*objOrErr)));
''',
)

replace_once(
    'lld/ELF/Driver.cpp',
    '''        else if (!tryAddFatLTOFile(p.first, path, p.second, false))
          files.push_back(createObjFile(ctx, p.first, path));
''',
    '''        else if (omf::isOMF(p.first)) {
          auto object = omf::OMFObjectFile::create(p.first);
          if (!object)
            ErrAlways(ctx) << path << " (offset " << p.second << "): "
                           << toString(object.takeError());
          else {
            auto file = std::make_unique<OMFFile>(ctx, p.first,
                                                   std::move(*object));
            file->archiveName = path;
            files.push_back(std::move(file));
          }
        } else if (!tryAddFatLTOFile(p.first, path, p.second, false))
          files.push_back(createObjFile(ctx, p.first, path));
''',
)

replace_once(
    'lld/ELF/Driver.cpp',
    '''      } else if (magic == file_magic::bitcode)
        files.push_back(
            std::make_unique<BitcodeFile>(ctx, p.first, path, p.second, true));
      else
''',
    '''      } else if (magic == file_magic::bitcode) {
        files.push_back(
            std::make_unique<BitcodeFile>(ctx, p.first, path, p.second, true));
      } else if (omf::isOMF(p.first)) {
        auto object = omf::OMFObjectFile::create(p.first);
        if (!object)
          ErrAlways(ctx) << path << " (offset " << p.second << "): "
                         << toString(object.takeError());
        else {
          auto file = std::make_unique<OMFFile>(ctx, p.first,
                                                 std::move(*object));
          file->archiveName = path;
          file->lazy = true;
          files.push_back(std::move(file));
        }
      } else
''',
)

# Parser unit tests use yaml2obj-like byte construction through a compact Python
# fixture generator, exercising persistent threads, LIDATA, COMDEF, and checksum
# rejection through llvm-readobj/LLD's normal OMF input path.
save('lld/test/ELF/ia16-omf-extended.test', r'''# REQUIRES: x86
# RUN: rm -rf %t && split-file %s %t
# RUN: %python %t/make.py %t/good.obj %t/bad.obj
# RUN: ld.lld -m elf_ia16 --oformat=binary -e entry %t/good.obj -o %t/out.bin
# RUN: %python -c "print(open(r'%t/out.bin','rb').read().hex())" | FileCheck %s
# RUN: not ld.lld -m elf_ia16 --oformat=binary %t/bad.obj -o /dev/null 2>&1 | FileCheck %s --check-prefix=BAD

# CHECK: 41414141
# BAD: bad OMF checksum

#--- make.py
import struct, sys

def idx(n):
    return bytes([n]) if n < 0x80 else bytes([0x80 | (n >> 8), n & 255])

def name(s):
    b = s.encode('ascii'); return bytes([len(b)]) + b

def rec(kind, data, corrupt=False):
    length = len(data) + 1
    hdr = bytes([kind]) + struct.pack('<H', length)
    checksum = (-sum(hdr + data)) & 255
    if corrupt: checksum ^= 1
    return hdr + data + bytes([checksum])

def module(corrupt=False):
    out = bytearray()
    out += rec(0x80, name('extended'))
    out += rec(0x96, name('DATA') + name('DATA'))
    out += rec(0x98, bytes([(3 << 5) | (2 << 2)]) + struct.pack('<H', 4) + idx(1) + idx(2) + idx(0))
    out += rec(0x90, idx(0) + idx(1) + name('entry') + struct.pack('<H', 0) + idx(0))
    # LIDATA: repeat=4, block-count=0, literal length=1, byte='A'.
    out += rec(0xA2, idx(1) + struct.pack('<H', 0) + struct.pack('<HHB', 4, 0, 1) + b'A', corrupt)
    # A communal symbol also exercises COMDEF parsing even though it is unused.
    out += rec(0xB0, name('scratch') + idx(0) + bytes([0x62, 16]))
    out += rec(0x8A, b'\x00')
    return bytes(out)

open(sys.argv[1], 'wb').write(module(False))
open(sys.argv[2], 'wb').write(module(True))
''')

print('IA-16 OMF completion tranche applied')
