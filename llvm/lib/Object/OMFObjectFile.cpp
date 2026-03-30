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
  return static_cast<size_t>(3) + len <= data.size();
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

Error OMFObjectFile::parseFIXUPP(const Record &rec) {
  auto content = rec.content();
  bool is32 = rec.is32Bit();
  size_t off = 0;

  // FIXUPP records contain a sequence of THREAD and FIXUP sub-records.
  // A sub-record starting with bit 7 = 1 is a FIXUP; bit 7 = 0 is a THREAD.
  //
  // We store per-thread state for frames and targets so that fixup sub-records
  // can reference them indirectly.

  // Thread state: up to 4 frame threads and 4 target threads.
  struct ThreadEntry {
    uint8_t method = 0;
    uint16_t index = 0;
  };
  // These are local to this FIXUPP record per the OMF spec (threads persist
  // across FIXUPP records in the module, but for MVP we keep them per-record;
  // most real-world objects re-establish threads before each fixup).
  // TODO: persist thread state across FIXUPP records if needed.
  ThreadEntry frameThreads[4];
  ThreadEntry targetThreads[4];

  while (off < content.size()) {
    uint8_t byte0 = content[off];

    if ((byte0 & 0x80) == 0) {
      // --- THREAD sub-record (TIS OMF spec) ---
      // Byte layout: 0 D Method[2:0] xx Thred[1:0]
      //   bit 7     = 0 (THREAD indicator)
      //   bit 6     = D (0 = target thread, 1 = frame thread)
      //   bits 5..2 = method (3-bit value in bits 4..2)
      //   bits 1..0 = thread number (0..3)
      bool isFrame = (byte0 >> 6) & 1;
      uint8_t method = (byte0 >> 2) & 0x07;
      uint8_t threadNum = byte0 & 0x03;
      off++;

      // If method < 3 (for target) or < 3 (for frame), an index field follows.
      // Frame methods: 0=seg, 1=grp, 2=ext need index; 4=seg(no disp),
      //   5=grp(no disp), 6=ext(no disp) reuse. Method 3 = frame from location.
      // Target methods: 0=seg+disp, 1=grp+disp, 2=ext+disp, 3=frame+disp,
      //   4=seg, 5=grp, 6=ext (same but no displacement).
      bool hasIndex;
      if (isFrame)
        hasIndex = (method <= 2); // frame methods 0,1,2 have index
      else
        hasIndex = (method <= 2) || (method >= 4 && method <= 6);

      uint16_t index = 0;
      if (hasIndex) {
        auto idx = readIndex(content, off);
        if (!idx)
          return idx.takeError();
        index = *idx;
      }

      if (isFrame) {
        frameThreads[threadNum].method = method;
        frameThreads[threadNum].index = index;
      } else {
        targetThreads[threadNum].method = method;
        targetThreads[threadNum].index = index;
      }
    } else {
      // --- FIXUP sub-record ---
      // Byte 0 (Locat byte, high):
      //   bit 7 = 1 (FIXUP indicator)
      //   bit 6 = M (1=segment-relative, 0=self-relative)
      //     NOTE: confusingly, M=1 means NOT self-relative
      //   bits 5..2 = Location type (4 bits)
      //   bits 1..0 = high 2 bits of data record offset
      // Byte 1 (Locat byte, low):
      //   bits 7..0 = low 8 bits of data record offset
      if (off + 1 >= content.size())
        return makeError("FIXUPP: truncated locat field");

      uint8_t byte1 = content[off + 1];
      off += 2;

      OMFFixup fix = {};
      fix.isSelfRelative = !((byte0 >> 6) & 1); // M=0 means self-relative
      fix.locationType = (byte0 >> 2) & 0x0F;
      fix.locationOffset = ((uint16_t)(byte0 & 0x03) << 8) | byte1;

      // Fix Data byte
      if (off >= content.size())
        return makeError("FIXUPP: truncated fix data byte");
      uint8_t fixData = content[off++];

      // Fix Data byte layout:
      //   bit 7: F (0=frame given by field, 1=frame given by thread)
      //   bits 6..4: Frame (frame method or thread number)
      //   bit 3: T (0=target given by field, 1=target given by thread)
      //   bit 2: P (0=target displacement present, 1=no displacement)
      //   bits 1..0: Targt (target method[1..0] or thread number)
      bool frameFromThread = (fixData >> 7) & 1;
      uint8_t frameField = (fixData >> 4) & 0x07;
      bool targetFromThread = (fixData >> 3) & 1;
      bool noDisplacement = (fixData >> 2) & 1;
      uint8_t targetField = fixData & 0x03;

      // Resolve frame (we note it but don't heavily use it for MVP).
      // uint8_t frameMethod;
      // uint16_t frameIndex = 0;
      if (frameFromThread) {
        // frameMethod = frameThreads[frameField & 0x03].method;
        // frameIndex = frameThreads[frameField & 0x03].index;
      } else {
        // frameMethod = frameField;
        if (frameField <= 2) {
          // Frame methods 0,1,2 have an index field.
          auto idx = readIndex(content, off);
          if (!idx)
            return idx.takeError();
          // frameIndex = *idx;
        }
        // Methods 3,4,5 have no index field.
      }

      // Resolve target.
      uint8_t targetMethod;
      uint16_t targetIndex;
      if (targetFromThread) {
        uint8_t threadNum = targetField & 0x03;
        targetMethod = targetThreads[threadNum].method;
        targetIndex = targetThreads[threadNum].index;
      } else {
        targetMethod = targetField; // only low 2 bits, P supplies bit 2
        if (!noDisplacement)
          targetMethod = targetField; // methods 0-3: with displacement
        else
          targetMethod = targetField + 4; // methods 4-7: no displacement
        auto idx = readIndex(content, off);
        if (!idx)
          return idx.takeError();
        targetIndex = *idx;
      }

      fix.fixMethod = targetMethod;
      fix.targetIndex = targetIndex;

      // Target displacement (16-bit for FIXUPP, 32-bit for FIXUPP32).
      fix.displacement = 0;
      if (!noDisplacement) {
        if (is32) {
          if (off + 4 > content.size())
            return makeError("FIXUPP32: truncated target displacement");
          fix.displacement =
              static_cast<int32_t>(read32le(content.data() + off));
          off += 4;
        } else {
          if (off + 2 > content.size())
            return makeError("FIXUPP: truncated target displacement");
          fix.displacement =
              static_cast<int16_t>(read16le(content.data() + off));
          off += 2;
        }
      }

      // Associate this fixup with the most recent LEDATA record.
      fix.ledataIndex =
          ledataRecords.empty() ? 0 : ledataRecords.size() - 1;

      fixups.push_back(fix);
    }
  }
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
  case FIXUPP:
    return parseFIXUPP(rec);
  default:
    // Skip unknown/unhandled records (COMENT, LIDATA, etc.)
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

//===----------------------------------------------------------------------===//
// OMF Library (.lib) support
//===----------------------------------------------------------------------===//

bool llvm::object::omf::isOMFLibrary(MemoryBufferRef buf) {
  auto data = arrayRefFromStringRef(buf.getBuffer());
  // A LIBHDR record is at least 3 bytes (type + 16-bit length) and starts
  // with 0xF0.  The record payload must contain at least page_size(2) +
  // dict_offset(4) + dict_size(2) = 8 bytes, plus the checksum byte, so
  // the length field should be >= 7 (content) + 1 (checksum).
  if (data.size() < 3)
    return false;
  if (data[0] != LIBHDR)
    return false;
  uint16_t len = read16le(data.data() + 1);
  // Sanity: the record must fit in the buffer.
  return static_cast<size_t>(3) + len <= data.size();
}

Error OMFLibraryReader::parse(MemoryBufferRef buf) {
  buffer = buf;
  auto data = arrayRefFromStringRef(buf.getBuffer());

  if (data.size() < 3 || data[0] != LIBHDR)
    return makeError("not an OMF library (missing LIBHDR)");

  // LIBHDR record: type(1) + length(2) + payload(length).
  uint16_t hdrLen = read16le(data.data() + 1);
  size_t hdrRecordSize = 3 + static_cast<size_t>(hdrLen);
  if (hdrRecordSize > data.size())
    return makeError("LIBHDR record extends past end of file");

  // The page size is the total LIBHDR record size (type + length + payload).
  // All modules are aligned to this boundary.
  pageSize = static_cast<uint16_t>(hdrRecordSize);
  if (pageSize == 0)
    return makeError("OMF library page size is zero");

  // The payload contains: dict_offset(4) + dict_size(2) at minimum,
  // but some libraries only have dict_offset(4). We mainly need it to
  // know where modules end.
  uint32_t dictOffset = 0;
  if (hdrLen >= 4 + 1) { // 4 bytes offset + checksum
    // payload starts at data[3]
    dictOffset = read32le(data.data() + 3);
  }

  // Scan modules starting at the first page boundary after LIBHDR.
  size_t pos = pageSize;
  size_t endPos = dictOffset > 0 ? std::min(static_cast<size_t>(dictOffset),
                                             data.size())
                                 : data.size();

  while (pos < endPos) {
    // Check if we hit LIBEND (0xF1) — marks end of modules.
    if (data[pos] == LIBEND)
      break;

    // Each module must start with THEADR (0x80) or LHEADR (0x82).
    if (data[pos] != THEADR && data[pos] != LHEADR) {
      // Could be padding; skip to next page.
      size_t nextPage = ((pos / pageSize) + 1) * pageSize;
      if (nextPage <= pos)
        break;
      pos = nextPage;
      continue;
    }

    // Scan forward through records until we find MODEND to determine
    // the module's extent.
    size_t moduleStart = pos;
    bool foundModend = false;
    while (pos < endPos) {
      if (pos + 3 > endPos)
        break;
      uint8_t recType = data[pos];
      uint16_t recLen = read16le(data.data() + pos + 1);
      size_t recEnd = pos + 3 + static_cast<size_t>(recLen);
      if (recEnd > endPos)
        break;

      uint8_t baseType = recType & ~1;
      pos = recEnd;

      if (baseType == MODEND) {
        foundModend = true;
        break;
      }
    }

    if (!foundModend && pos >= endPos)
      break; // truncated last module — skip it

    size_t moduleSize = pos - moduleStart;

    // Create a MemoryBufferRef for this module's byte range.
    StringRef moduleData(
        reinterpret_cast<const char *>(data.data() + moduleStart), moduleSize);
    OMFLibraryMember member;
    member.buffer = MemoryBufferRef(moduleData, buf.getBufferIdentifier());
    member.offset = moduleStart;
    members.push_back(member);

    // Advance to the next page boundary.
    size_t nextPage = ((pos + pageSize - 1) / pageSize) * pageSize;
    pos = nextPage;
  }

  return Error::success();
}

Expected<std::unique_ptr<OMFLibraryReader>>
OMFLibraryReader::create(MemoryBufferRef buf) {
  auto reader = std::unique_ptr<OMFLibraryReader>(new OMFLibraryReader());
  if (Error e = reader->parse(buf))
    return std::move(e);
  return std::move(reader);
}
