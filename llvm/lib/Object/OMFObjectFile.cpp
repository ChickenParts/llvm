//===- OMFObjectFile.cpp - OMF object file parser -------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Read-only parser for Intel/Microsoft OMF object files (.obj).
// Extracts LNAMES, SEGDEF, GRPDEF, PUBDEF, EXTDEF, and LEDATA records.
//
//===----------------------------------------------------------------------===//

#include "llvm/Object/OMF.h"
#include "llvm/ADT/StringExtras.h"
#include "llvm/Support/Endian.h"
#include "llvm/Support/Error.h"
#include "llvm/Support/FormatVariadic.h"

using namespace llvm;
using namespace llvm::object::omf;
using namespace llvm::support::endian;

static Error makeError(const Twine &msg) {
  return make_error<StringError>(msg, inconvertibleErrorCode());
}

bool llvm::object::omf::isOMF(MemoryBufferRef buf) {
  auto data = arrayRefFromStringRef(buf.getBuffer());
  if (data.size() < 3)
    return false;
  uint8_t type = data[0];
  // An OMF file starts with THEADR (0x80) or LHEADR (0x82).
  if (type != THEADR && type != LHEADR)
    return false;
  // Sanity-check: record length must not exceed buffer.
  uint16_t len = read16le(data.data() + 1);
  return 3 + len <= data.size();
}

Expected<StringRef> OMFObjectFile::readString(ArrayRef<uint8_t> data,
                                              size_t &offset) {
  if (offset >= data.size())
    return makeError("unexpected end of record reading string length");
  uint8_t len = data[offset++];
  if (offset + len > data.size())
    return makeError("string extends past end of record");
  StringRef s(reinterpret_cast<const char *>(data.data() + offset), len);
  offset += len;
  return s;
}

Expected<uint16_t> OMFObjectFile::readIndex(ArrayRef<uint8_t> data,
                                            size_t &offset) {
  if (offset >= data.size())
    return makeError("unexpected end of record reading index");
  uint8_t first = data[offset++];
  if (first < 0x80)
    return static_cast<uint16_t>(first);
  // Two-byte index: high 7 bits of first byte, then low 8 bits.
  if (offset >= data.size())
    return makeError("unexpected end of record reading 2-byte index");
  uint8_t second = data[offset++];
  return static_cast<uint16_t>(((first & 0x7F) << 8) | second);
}

Error OMFObjectFile::parseTHEADR(const Record &rec) {
  auto content = rec.content();
  size_t off = 0;
  auto nameOrErr = readString(content, off);
  if (!nameOrErr)
    return nameOrErr.takeError();
  moduleName = nameOrErr->str();
  return Error::success();
}

Error OMFObjectFile::parseLNAMES(const Record &rec) {
  auto content = rec.content();
  size_t off = 0;
  while (off < content.size()) {
    auto nameOrErr = readString(content, off);
    if (!nameOrErr)
      return nameOrErr.takeError();
    lnames.push_back(nameOrErr->str());
  }
  return Error::success();
}

Error OMFObjectFile::parseSEGDEF(const Record &rec) {
  auto content = rec.content();
  bool is32 = rec.is32Bit();
  size_t off = 0;

  if (off >= content.size())
    return makeError("SEGDEF record too short");

  // ACBP byte
  uint8_t acbp = content[off++];
  SegdefEntry seg = {};
  seg.alignment = (acbp >> 5) & 0x07;
  seg.combination = (acbp >> 2) & 0x07;
  seg.big = (acbp >> 1) & 0x01;
  seg.use32 = acbp & 0x01;

  // If alignment is 0 (absolute segment), skip frame and offset fields.
  if (seg.alignment == 0) {
    if (off + 3 > content.size())
      return makeError("SEGDEF absolute segment fields truncated");
    off += 3; // frame (2) + offset (1)
  }

  // Segment length
  if (is32) {
    if (off + 4 > content.size())
      return makeError("SEGDEF32 length truncated");
    seg.length = read32le(content.data() + off);
    off += 4;
  } else {
    if (off + 2 > content.size())
      return makeError("SEGDEF length truncated");
    seg.length = read16le(content.data() + off);
    off += 2;
  }
  if (seg.big)
    seg.length = is32 ? 0x100000000ULL : 0x10000;

  // Name, class, overlay indices
  auto nameIdx = readIndex(content, off);
  if (!nameIdx)
    return nameIdx.takeError();
  seg.nameIndex = *nameIdx;

  auto classIdx = readIndex(content, off);
  if (!classIdx)
    return classIdx.takeError();
  seg.classIndex = *classIdx;

  auto overlayIdx = readIndex(content, off);
  if (!overlayIdx)
    return overlayIdx.takeError();
  seg.overlayIndex = *overlayIdx;

  segdefs.push_back(seg);
  return Error::success();
}

Error OMFObjectFile::parseGRPDEF(const Record &rec) {
  auto content = rec.content();
  size_t off = 0;

  GrpdefEntry grp = {};
  auto nameIdx = readIndex(content, off);
  if (!nameIdx)
    return nameIdx.takeError();
  grp.nameIndex = *nameIdx;

  // Remaining bytes are (type, segIndex) pairs where type is always 0xFF.
  while (off < content.size()) {
    if (off + 1 > content.size())
      return makeError("GRPDEF truncated at descriptor type");
    uint8_t descType = content[off++];
    (void)descType; // should be 0xFF
    auto segIdx = readIndex(content, off);
    if (!segIdx)
      return segIdx.takeError();
    grp.segIndices.push_back(*segIdx);
  }

  grpdefs.push_back(std::move(grp));
  return Error::success();
}

Error OMFObjectFile::parsePUBDEF(const Record &rec) {
  auto content = rec.content();
  bool is32 = rec.is32Bit();
  size_t off = 0;

  auto grpIdx = readIndex(content, off);
  if (!grpIdx)
    return grpIdx.takeError();
  auto segIdx = readIndex(content, off);
  if (!segIdx)
    return segIdx.takeError();

  // If segIndex is 0, there's a 16-bit base frame field.
  if (*segIdx == 0) {
    if (off + 2 > content.size())
      return makeError("PUBDEF base frame truncated");
    off += 2;
  }

  while (off < content.size()) {
    PubdefSymbol sym = {};
    sym.grpIndex = *grpIdx;
    sym.segIndex = *segIdx;

    auto nameOrErr = readString(content, off);
    if (!nameOrErr)
      return nameOrErr.takeError();
    sym.name = nameOrErr->str();

    if (is32) {
      if (off + 4 > content.size())
        return makeError("PUBDEF32 offset truncated");
      sym.offset = read32le(content.data() + off);
      off += 4;
    } else {
      if (off + 2 > content.size())
        return makeError("PUBDEF offset truncated");
      sym.offset = read16le(content.data() + off);
      off += 2;
    }

    auto typeIdx = readIndex(content, off);
    if (!typeIdx)
      return typeIdx.takeError();
    sym.typeIndex = static_cast<uint8_t>(*typeIdx);

    pubdefs.push_back(std::move(sym));
  }
  return Error::success();
}

Error OMFObjectFile::parseEXTDEF(const Record &rec) {
  auto content = rec.content();
  size_t off = 0;

  while (off < content.size()) {
    ExtdefSymbol sym = {};
    auto nameOrErr = readString(content, off);
    if (!nameOrErr)
      return nameOrErr.takeError();
    sym.name = nameOrErr->str();

    auto typeIdx = readIndex(content, off);
    if (!typeIdx)
      return typeIdx.takeError();
    sym.typeIndex = static_cast<uint8_t>(*typeIdx);

    extdefs.push_back(std::move(sym));
  }
  return Error::success();
}

Error OMFObjectFile::parseLEDATA(const Record &rec) {
  auto content = rec.content();
  bool is32 = rec.is32Bit();
  size_t off = 0;

  auto segIdx = readIndex(content, off);
  if (!segIdx)
    return segIdx.takeError();

  LedataRecord lr = {};
  lr.segIndex = *segIdx;

  if (is32) {
    if (off + 4 > content.size())
      return makeError("LEDATA32 offset truncated");
    lr.offset = read32le(content.data() + off);
    off += 4;
  } else {
    if (off + 2 > content.size())
      return makeError("LEDATA offset truncated");
    lr.offset = read16le(content.data() + off);
    off += 2;
  }

  lr.data = content.slice(off);
  ledataRecords.push_back(lr);
  return Error::success();
}

Error OMFObjectFile::parseRecord(const Record &rec) {
  // Strip the 32-bit flag for switching.
  uint8_t baseType = rec.type & ~1;

  switch (baseType) {
  case THEADR:
  case LHEADR:
    return parseTHEADR(rec);
  case LNAMES:
    return parseLNAMES(rec);
  case SEGDEF:
    return parseSEGDEF(rec);
  case GRPDEF:
    return parseGRPDEF(rec);
  case PUBDEF:
  case LPUBDEF:
    return parsePUBDEF(rec);
  case EXTDEF:
  case LEXTDEF:
    return parseEXTDEF(rec);
  case LEDATA:
    return parseLEDATA(rec);
  default:
    // Skip unknown/unhandled records (COMENT, FIXUPP, LIDATA, etc.)
    return Error::success();
  }
}

Error OMFObjectFile::parse(MemoryBufferRef buf) {
  buffer = buf;
  auto data = arrayRefFromStringRef(buf.getBuffer());

  // Initialise index-0 placeholders for 1-based arrays.
  lnames.push_back(""); // LNAMES index 0 = empty
  segdefs.push_back(SegdefEntry{}); // SEGDEF index 0 = dummy
  grpdefs.push_back(GrpdefEntry{}); // GRPDEF index 0 = dummy

  size_t pos = 0;
  while (pos < data.size()) {
    if (pos + 3 > data.size())
      return makeError("truncated OMF record header at offset " +
                        Twine(pos));
    uint8_t type = data[pos];
    uint16_t len = read16le(data.data() + pos + 1);
    pos += 3;

    if (pos + len > data.size())
      return makeError("OMF record at offset " + Twine(pos - 3) +
                        " extends past end of file");

    Record rec;
    rec.type = type;
    rec.data = data.slice(pos, len);
    pos += len;

    if (Error e = parseRecord(rec))
      return e;

    // MODEND terminates the module.
    uint8_t baseType = type & ~1;
    if (baseType == MODEND)
      break;
  }

  return Error::success();
}

Expected<std::unique_ptr<OMFObjectFile>>
OMFObjectFile::create(MemoryBufferRef buf) {
  auto obj = std::unique_ptr<OMFObjectFile>(new OMFObjectFile());
  if (Error e = obj->parse(buf))
    return std::move(e);
  return std::move(obj);
}
