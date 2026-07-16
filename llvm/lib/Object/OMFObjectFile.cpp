//===- OMFObjectFile.cpp - OMF object file parser -------------------------===//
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
#include "llvm/Support/MathExtras.h"
#include <algorithm>
#include <limits>

using namespace llvm;
using namespace llvm::object::omf;
using namespace llvm::support::endian;

static Error makeError(const Twine &msg) {
  return make_error<StringError>(msg, inconvertibleErrorCode());
}

static bool recordFits(ArrayRef<uint8_t> data, size_t offset) {
  if (offset + 3 > data.size())
    return false;
  uint16_t length = read16le(data.data() + offset + 1);
  return offset + 3 + static_cast<size_t>(length) <= data.size();
}

bool llvm::object::omf::isOMF(MemoryBufferRef buf) {
  ArrayRef<uint8_t> data = arrayRefFromStringRef(buf.getBuffer());
  if (!recordFits(data, 0))
    return false;
  return data[0] == THEADR || data[0] == LHEADR;
}

Expected<StringRef> OMFObjectFile::readString(ArrayRef<uint8_t> data,
                                              size_t &offset) {
  if (offset >= data.size())
    return makeError("unexpected end of OMF record reading string length");
  uint8_t length = data[offset++];
  if (offset + length > data.size())
    return makeError("OMF string extends past end of record");
  StringRef result(reinterpret_cast<const char *>(data.data() + offset), length);
  offset += length;
  return result;
}

Expected<uint16_t> OMFObjectFile::readIndex(ArrayRef<uint8_t> data,
                                            size_t &offset) {
  if (offset >= data.size())
    return makeError("unexpected end of OMF record reading index");
  uint8_t first = data[offset++];
  if (first < 0x80)
    return first;
  if (offset >= data.size())
    return makeError("truncated two-byte OMF index");
  return static_cast<uint16_t>(((first & 0x7f) << 8) | data[offset++]);
}

Expected<uint64_t> OMFObjectFile::readLeaf(ArrayRef<uint8_t> data,
                                           size_t &offset) {
  if (offset >= data.size())
    return makeError("truncated OMF communal leaf");
  uint8_t leaf = data[offset++];
  if (leaf <= 0x80)
    return leaf;

  unsigned width = 0;
  switch (leaf) {
  case 0x81:
    width = 2;
    break;
  case 0x84:
    width = 3;
    break;
  case 0x88:
    width = 4;
    break;
  default:
    return makeError("invalid OMF communal leaf code " + Twine(leaf));
  }
  if (offset + width > data.size())
    return makeError("truncated OMF communal leaf value");

  uint64_t value = 0;
  for (unsigned i = 0; i != width; ++i)
    value |= uint64_t(data[offset++]) << (i * 8);
  return value;
}

Error OMFObjectFile::validateRecord(const Record &rec) {
  if (rec.data.empty())
    return makeError("OMF record at offset " + Twine(rec.fileOffset) +
                     " has no checksum byte");

  // A zero checksum byte explicitly disables validation in classic OMF.
  if (rec.data.back() == 0)
    return Error::success();

  uint16_t length = rec.data.size();
  uint8_t sum = rec.type;
  sum += static_cast<uint8_t>(length);
  sum += static_cast<uint8_t>(length >> 8);
  for (uint8_t byte : rec.data)
    sum += byte;
  if (sum != 0)
    return makeError("bad OMF checksum in record at offset " +
                     Twine(rec.fileOffset));
  return Error::success();
}

Error OMFObjectFile::parseTHEADR(const Record &rec) {
  ArrayRef<uint8_t> content = rec.content();
  size_t offset = 0;
  Expected<StringRef> name = readString(content, offset);
  if (!name)
    return name.takeError();
  moduleName = name->str();
  return Error::success();
}

Error OMFObjectFile::parseLNAMES(const Record &rec) {
  ArrayRef<uint8_t> content = rec.content();
  size_t offset = 0;
  while (offset < content.size()) {
    Expected<StringRef> name = readString(content, offset);
    if (!name)
      return name.takeError();
    lnames.push_back(name->str());
  }
  return Error::success();
}

Error OMFObjectFile::parseSEGDEF(const Record &rec) {
  ArrayRef<uint8_t> content = rec.content();
  size_t offset = 0;
  if (content.empty())
    return makeError("SEGDEF record is empty");

  uint8_t acbp = content[offset++];
  SegdefEntry segment;
  segment.alignment = (acbp >> 5) & 7;
  segment.combination = (acbp >> 2) & 7;
  segment.big = acbp & 2;
  segment.use32 = acbp & 1;

  if (segment.alignment == 0) {
    if (offset + 3 > content.size())
      return makeError("truncated absolute SEGDEF");
    segment.absoluteFrame = read16le(content.data() + offset);
    offset += 2;
    segment.absoluteOffset = content[offset++];
  }

  unsigned width = rec.is32Bit() ? 4 : 2;
  if (offset + width > content.size())
    return makeError("truncated SEGDEF length");
  segment.length = width == 4 ? read32le(content.data() + offset)
                              : read16le(content.data() + offset);
  offset += width;
  if (segment.big)
    segment.length = rec.is32Bit() ? uint64_t(1) << 32 : uint64_t(1) << 16;

  Expected<uint16_t> name = readIndex(content, offset);
  if (!name)
    return name.takeError();
  Expected<uint16_t> cls = readIndex(content, offset);
  if (!cls)
    return cls.takeError();
  Expected<uint16_t> overlay = readIndex(content, offset);
  if (!overlay)
    return overlay.takeError();
  segment.nameIndex = *name;
  segment.classIndex = *cls;
  segment.overlayIndex = *overlay;

  // Easy OMF appends one access-attribute byte to SEGDEF. Preserve it so
  // tools can round-trip and diagnose the extension without rejecting valid
  // Watcom/Phar Lap objects.
  if (offset < content.size()) {
    if (content.size() - offset != 1)
      return makeError("unexpected trailing bytes in SEGDEF");
    segment.hasAccessAttribute = true;
    segment.accessAttribute = content[offset++];
  }
  segdefs.push_back(segment);
  return Error::success();
}

Error OMFObjectFile::parseGRPDEF(const Record &rec) {
  ArrayRef<uint8_t> content = rec.content();
  size_t offset = 0;
  Expected<uint16_t> name = readIndex(content, offset);
  if (!name)
    return name.takeError();

  GrpdefEntry group;
  group.nameIndex = *name;
  while (offset < content.size()) {
    uint8_t descriptor = content[offset++];
    Expected<uint16_t> index = readIndex(content, offset);
    if (!index)
      return index.takeError();
    if (descriptor == 0xff)
      group.segIndices.push_back(*index);
    else if (descriptor == 0xfe)
      group.extIndices.push_back(*index);
    else
      return makeError("unsupported GRPDEF descriptor " + Twine(descriptor));
  }
  grpdefs.push_back(std::move(group));
  return Error::success();
}

Error OMFObjectFile::parsePUBDEF(const Record &rec) {
  ArrayRef<uint8_t> content = rec.content();
  size_t offset = 0;
  Expected<uint16_t> group = readIndex(content, offset);
  if (!group)
    return group.takeError();
  Expected<uint16_t> segment = readIndex(content, offset);
  if (!segment)
    return segment.takeError();

  uint16_t frame = 0;
  if (*group == 0 && *segment == 0) {
    if (offset + 2 > content.size())
      return makeError("truncated PUBDEF absolute frame");
    frame = read16le(content.data() + offset);
    offset += 2;
  }

  while (offset < content.size()) {
    PubdefSymbol symbol;
    symbol.grpIndex = *group;
    symbol.segIndex = *segment;
    symbol.frame = frame;
    symbol.isLocal = (rec.type & 0xfe) == LPUBDEF;

    Expected<StringRef> name = readString(content, offset);
    if (!name)
      return name.takeError();
    symbol.name = name->str();

    unsigned width = rec.is32Bit() ? 4 : 2;
    if (offset + width > content.size())
      return makeError("truncated PUBDEF offset");
    symbol.offset = width == 4 ? read32le(content.data() + offset)
                               : read16le(content.data() + offset);
    offset += width;

    Expected<uint16_t> type = readIndex(content, offset);
    if (!type)
      return type.takeError();
    symbol.typeIndex = *type;
    pubdefs.push_back(std::move(symbol));
  }
  return Error::success();
}

Error OMFObjectFile::parseEXTDEF(const Record &rec) {
  ArrayRef<uint8_t> content = rec.content();
  size_t offset = 0;
  while (offset < content.size()) {
    ExtdefSymbol symbol;
    Expected<StringRef> name = readString(content, offset);
    if (!name)
      return name.takeError();
    Expected<uint16_t> type = readIndex(content, offset);
    if (!type)
      return type.takeError();
    symbol.name = name->str();
    symbol.typeIndex = *type;
    symbol.isLocal = (rec.type & 0xfe) == LEXTDEF;
    extdefs.push_back(std::move(symbol));
  }
  return Error::success();
}

Error OMFObjectFile::parseCOMDEF(const Record &rec) {
  ArrayRef<uint8_t> content = rec.content();
  size_t offset = 0;
  while (offset < content.size()) {
    ExtdefSymbol symbol;
    Expected<StringRef> name = readString(content, offset);
    if (!name)
      return name.takeError();
    Expected<uint16_t> type = readIndex(content, offset);
    if (!type)
      return type.takeError();
    if (offset >= content.size())
      return makeError("truncated COMDEF kind");

    symbol.name = name->str();
    symbol.typeIndex = *type;
    symbol.kind = ExtdefKind::Communal;
    symbol.isLocal = rec.type == LCOMDEF;
    uint8_t kind = content[offset++];
    if (kind != 0x61 && kind != 0x62)
      return makeError("invalid COMDEF allocation kind " + Twine(kind));

    Expected<uint64_t> first = readLeaf(content, offset);
    if (!first)
      return first.takeError();
    symbol.isFarCommunal = kind == 0x61;
    if (symbol.isFarCommunal) {
      Expected<uint64_t> second = readLeaf(content, offset);
      if (!second)
        return second.takeError();
      uint64_t product = 0;
      if (llvm::MulOverflow(*first, *second, product))
        return makeError("COMDEF size overflows 64 bits");
      symbol.size = product;
    } else {
      symbol.size = *first;
    }
    extdefs.push_back(std::move(symbol));
  }
  return Error::success();
}

Error OMFObjectFile::parseCEXTDEF(const Record &rec) {
  ArrayRef<uint8_t> content = rec.content();
  size_t offset = 0;
  while (offset < content.size()) {
    Expected<uint16_t> nameIndex = readIndex(content, offset);
    if (!nameIndex)
      return nameIndex.takeError();
    Expected<uint16_t> type = readIndex(content, offset);
    if (!type)
      return type.takeError();
    if (*nameIndex == 0 || *nameIndex >= lnames.size())
      return makeError("CEXTDEF references invalid LNAMES index " +
                       Twine(*nameIndex));

    ExtdefSymbol symbol;
    symbol.name = lnames[*nameIndex];
    symbol.typeIndex = *type;
    symbol.kind = ExtdefKind::ComdatReference;
    extdefs.push_back(std::move(symbol));
  }
  return Error::success();
}

Error OMFObjectFile::expandIteratedBlock(
    ArrayRef<uint8_t> encoded, size_t &offset, bool is32, unsigned depth,
    SmallVectorImpl<uint8_t> &output,
    SmallVectorImpl<SmallVector<uint32_t, 2>> &mapping) {
  if (depth > 64)
    return makeError("LIDATA nesting exceeds 64 levels");

  unsigned repeatWidth = is32 ? 4 : 2;
  if (offset + repeatWidth + 2 > encoded.size())
    return makeError("truncated LIDATA block header");
  uint64_t repeat = is32 ? read32le(encoded.data() + offset)
                         : read16le(encoded.data() + offset);
  offset += repeatWidth;
  uint16_t blockCount = read16le(encoded.data() + offset);
  offset += 2;

  SmallVector<uint8_t, 0> unit;
  SmallVector<SmallVector<uint32_t, 2>, 0> unitMap(encoded.size());
  if (blockCount == 0) {
    if (offset >= encoded.size())
      return makeError("truncated LIDATA literal length");
    uint8_t length = encoded[offset++];
    if (offset + length > encoded.size())
      return makeError("truncated LIDATA literal bytes");
    size_t literalOffset = offset;
    unit.append(encoded.begin() + offset, encoded.begin() + offset + length);
    for (unsigned i = 0; i != length; ++i)
      unitMap[literalOffset + i].push_back(i);
    offset += length;
  } else {
    for (unsigned i = 0; i != blockCount; ++i) {
      SmallVector<uint8_t, 0> child;
      SmallVector<SmallVector<uint32_t, 2>, 0> childMap(encoded.size());
      if (Error e = expandIteratedBlock(encoded, offset, is32, depth + 1,
                                        child, childMap))
        return e;
      uint32_t base = unit.size();
      unit.append(child.begin(), child.end());
      for (size_t source = 0; source != childMap.size(); ++source)
        for (uint32_t position : childMap[source])
          unitMap[source].push_back(base + position);
    }
  }

  constexpr uint64_t MaxExpandedSize = uint64_t(256) << 20;
  if (unit.size() && repeat > (MaxExpandedSize - output.size()) / unit.size())
    return makeError("LIDATA expansion exceeds 256 MiB safety limit");

  for (uint64_t iteration = 0; iteration != repeat; ++iteration) {
    uint32_t base = output.size();
    output.append(unit.begin(), unit.end());
    for (size_t source = 0; source != unitMap.size(); ++source)
      for (uint32_t position : unitMap[source])
        mapping[source].push_back(base + position);
  }
  return Error::success();
}

Error OMFObjectFile::expandIterated(
    ArrayRef<uint8_t> encoded, bool is32, SmallVectorImpl<uint8_t> &output,
    SmallVectorImpl<SmallVector<uint32_t, 2>> &mapping) {
  mapping.clear();
  mapping.resize(encoded.size());
  size_t offset = 0;
  while (offset < encoded.size())
    if (Error e =
            expandIteratedBlock(encoded, offset, is32, 0, output, mapping))
      return e;
  return Error::success();
}

Error OMFObjectFile::parseLEDATA(const Record &rec) {
  ArrayRef<uint8_t> content = rec.content();
  size_t offset = 0;
  Expected<uint16_t> segment = readIndex(content, offset);
  if (!segment)
    return segment.takeError();

  LedataRecord data;
  data.segIndex = *segment;
  unsigned width = rec.is32Bit() ? 4 : 2;
  if (offset + width > content.size())
    return makeError("truncated LEDATA offset");
  data.offset = width == 4 ? read32le(content.data() + offset)
                           : read16le(content.data() + offset);
  offset += width;
  ArrayRef<uint8_t> bytes = content.drop_front(offset);
  data.data.append(bytes.begin(), bytes.end());
  data.sourceOffsets.resize(bytes.size());
  for (uint32_t i = 0; i != bytes.size(); ++i)
    data.sourceOffsets[i].push_back(i);

  ledataRecords.push_back(std::move(data));
  lastDataRecord = ledataRecords.size() - 1;
  return Error::success();
}

Error OMFObjectFile::parseLIDATA(const Record &rec) {
  ArrayRef<uint8_t> content = rec.content();
  size_t offset = 0;
  Expected<uint16_t> segment = readIndex(content, offset);
  if (!segment)
    return segment.takeError();

  LedataRecord data;
  data.segIndex = *segment;
  data.iterated = true;
  unsigned width = rec.is32Bit() ? 4 : 2;
  if (offset + width > content.size())
    return makeError("truncated LIDATA offset");
  data.offset = width == 4 ? read32le(content.data() + offset)
                           : read16le(content.data() + offset);
  offset += width;

  ArrayRef<uint8_t> encoded = content.drop_front(offset);
  if (Error e =
          expandIterated(encoded, rec.is32Bit(), data.data, data.sourceOffsets))
    return e;
  ledataRecords.push_back(std::move(data));
  lastDataRecord = ledataRecords.size() - 1;
  return Error::success();
}

Error OMFObjectFile::parseCOMDAT(const Record &rec) {
  ArrayRef<uint8_t> content = rec.content();
  size_t offset = 0;
  if (content.size() < 3)
    return makeError("COMDAT record is too short");

  ComdatRecord comdat;
  comdat.flags = content[offset++];
  comdat.attributes = content[offset++];
  comdat.alignment = content[offset++];
  comdat.is32Bit = rec.is32Bit();
  comdat.iterated = comdat.flags & 0x02;
  comdat.continuation = comdat.flags & 0x01;
  comdat.isLocal = comdat.flags & 0x04;

  unsigned width = rec.is32Bit() ? 4 : 2;
  if (offset + width > content.size())
    return makeError("truncated COMDAT data offset");
  comdat.offset = width == 4 ? read32le(content.data() + offset)
                             : read16le(content.data() + offset);
  offset += width;

  Expected<uint16_t> type = readIndex(content, offset);
  if (!type)
    return type.takeError();
  comdat.typeIndex = *type;

  if ((comdat.attributes & 0x0f) == 0) {
    Expected<uint16_t> group = readIndex(content, offset);
    if (!group)
      return group.takeError();
    Expected<uint16_t> segment = readIndex(content, offset);
    if (!segment)
      return segment.takeError();
    comdat.baseGroupIndex = *group;
    comdat.baseSegmentIndex = *segment;
    if (!*group && !*segment) {
      if (offset + 2 > content.size())
        return makeError("truncated absolute COMDAT frame");
      comdat.baseFrame = read16le(content.data() + offset);
      offset += 2;
    }
  }

  Expected<uint16_t> publicName = readIndex(content, offset);
  if (!publicName)
    return publicName.takeError();
  if (*publicName == 0 || *publicName >= lnames.size())
    return makeError("COMDAT references invalid LNAMES index " +
                     Twine(*publicName));
  comdat.publicNameIndex = *publicName;

  uint16_t comdatIndex = 0;
  if (comdat.continuation) {
    for (size_t i = comdats.size(); i > 1; --i)
      if (comdats[i - 1].publicNameIndex == comdat.publicNameIndex) {
        comdatIndex = static_cast<uint16_t>(i - 1);
        break;
      }
    if (!comdatIndex)
      return makeError("COMDAT continuation has no preceding definition");
  } else {
    comdats.push_back(comdat);
    comdatIndex = static_cast<uint16_t>(comdats.size() - 1);
  }

  LedataRecord data;
  data.offset = comdat.offset;
  data.comdatIndex = comdatIndex;
  data.iterated = comdat.iterated;
  ArrayRef<uint8_t> payload = content.drop_front(offset);
  if (comdat.iterated) {
    if (Error e = expandIterated(payload, rec.is32Bit(), data.data,
                                 data.sourceOffsets))
      return e;
  } else {
    data.data.append(payload.begin(), payload.end());
    data.sourceOffsets.resize(payload.size());
    for (uint32_t i = 0; i != payload.size(); ++i)
      data.sourceOffsets[i].push_back(i);
  }
  ledataRecords.push_back(std::move(data));
  lastDataRecord = ledataRecords.size() - 1;
  return Error::success();
}

static bool methodHasDatum(bool frame, uint8_t method) {
  // Frame: SEG/GRP/EXT/ABS carry a datum; LOC/TARG/NONE do not.
  // Target: SEG/GRP/EXT/ABS always carry a datum. P controls only the
  // displacement that follows a FIXUP, not the target datum itself.
  return method <= 3;
}

Error OMFObjectFile::parseFIXUPP(const Record &rec) {
  ArrayRef<uint8_t> content = rec.content();
  size_t offset = 0;
  if (lastDataRecord == static_cast<size_t>(-1))
    return makeError("FIXUPP appears before LEDATA, LIDATA or COMDAT");

  auto readThreadDatum = [&](bool frame, uint8_t method,
                             uint16_t &datum) -> Error {
    datum = 0;
    if (!methodHasDatum(frame, method))
      return Error::success();
    if (method == 3) {
      if (offset + 2 > content.size())
        return makeError("truncated absolute FIXUPP datum");
      datum = read16le(content.data() + offset);
      offset += 2;
      return Error::success();
    }
    Expected<uint16_t> index = readIndex(content, offset);
    if (!index)
      return index.takeError();
    datum = *index;
    return Error::success();
  };

  while (offset < content.size()) {
    uint8_t first = content[offset++];
    if ((first & 0x80) == 0) {
      bool frame = first & 0x40;
      uint8_t method = (first >> 2) & (frame ? 7 : 3);
      if (frame && method == 7)
        return makeError("THREAD uses reserved frame method 7");
      uint8_t number = first & 3;
      ThreadEntry &thread =
          frame ? frameThreads[number] : targetThreads[number];
      thread.method = method;
      if (Error e = readThreadDatum(frame, method, thread.index))
        return e;
      thread.valid = true;
      continue;
    }

    if (offset >= content.size())
      return makeError("truncated FIXUPP LOCAT field");
    uint32_t sourceLocation = ((first & 3) << 8) | content[offset++];
    uint8_t locationType = (first >> 2) & 0x0f;
    bool selfRelative = !(first & 0x40);
    if (offset >= content.size())
      return makeError("truncated FIXUPP Fix Data byte");
    uint8_t fixData = content[offset++];

    uint8_t frameMethod;
    uint16_t frameIndex;
    if (fixData & 0x80) {
      ThreadEntry &thread = frameThreads[(fixData >> 4) & 3];
      if (!thread.valid)
        return makeError("FIXUPP references an undefined frame thread");
      frameMethod = thread.method;
      frameIndex = thread.index;
    } else {
      frameMethod = (fixData >> 4) & 7;
      if (frameMethod == 7)
        return makeError("FIXUPP uses reserved frame method 7");
      if (Error e = readThreadDatum(true, frameMethod, frameIndex))
        return e;
    }

    uint8_t targetMethod;
    uint16_t targetIndex;
    if (fixData & 0x08) {
      ThreadEntry &thread = targetThreads[fixData & 3];
      if (!thread.valid)
        return makeError("FIXUPP references an undefined target thread");
      targetMethod = thread.method;
      targetIndex = thread.index;
    } else {
      targetMethod = fixData & 3;
      if (Error e = readThreadDatum(false, targetMethod, targetIndex))
        return e;
    }

    bool noDisplacement = fixData & 0x04;
    int32_t displacement = 0;
    if (!noDisplacement) {
      unsigned width = rec.is32Bit() ? 4 : 2;
      if (offset + width > content.size())
        return makeError("truncated FIXUPP target displacement");
      displacement =
          width == 4
              ? static_cast<int32_t>(read32le(content.data() + offset))
              : static_cast<int16_t>(read16le(content.data() + offset));
      offset += width;
    }

    const LedataRecord &data = ledataRecords[lastDataRecord];
    if (sourceLocation >= data.sourceOffsets.size() ||
        data.sourceOffsets[sourceLocation].empty())
      return makeError("FIXUPP location does not identify an emitted data byte");

    for (uint32_t expandedLocation : data.sourceOffsets[sourceLocation]) {
      OMFFixup fixup;
      fixup.locationOffset = expandedLocation;
      fixup.locationType = locationType;
      fixup.isSelfRelative = selfRelative;
      fixup.loaderResolved = locationType == 5 || locationType == 13;
      fixup.frameMethod = frameMethod;
      fixup.frameIndex = frameIndex;
      fixup.targetMethod = targetMethod;
      fixup.targetIndex = targetIndex;
      fixup.noDisplacement = noDisplacement;
      fixup.fixMethod = targetMethod | (noDisplacement ? 4 : 0);
      fixup.displacement = displacement;
      fixup.ledataIndex = lastDataRecord;
      fixups.push_back(fixup);
    }
  }
  return Error::success();
}

Error OMFObjectFile::parseCOMENT(const Record &rec) {
  ArrayRef<uint8_t> content = rec.content();
  if (content.size() < 2)
    return makeError("COMENT record is too short");
  uint8_t commentClass = content[1];
  if (commentClass != 0xa8 && commentClass != 0xa9)
    return Error::success();

  size_t offset = 2;
  while (offset < content.size()) {
    Expected<uint16_t> weak = readIndex(content, offset);
    if (!weak)
      return weak.takeError();
    Expected<uint16_t> fallback = readIndex(content, offset);
    if (!fallback)
      return fallback.takeError();
    weakExternals.push_back({*weak, *fallback, commentClass == 0xa9});
  }
  return Error::success();
}

Error OMFObjectFile::parseALIAS(const Record &rec) {
  ArrayRef<uint8_t> content = rec.content();
  size_t offset = 0;
  while (offset < content.size()) {
    Expected<StringRef> alias = readString(content, offset);
    if (!alias)
      return alias.takeError();
    Expected<StringRef> target = readString(content, offset);
    if (!target)
      return target.takeError();
    aliases.push_back({alias->str(), target->str()});
  }
  return Error::success();
}

Error OMFObjectFile::parseBAKPAT(const Record &rec) {
  ArrayRef<uint8_t> content = rec.content();
  size_t offset = 0;
  BackpatchRecord patch;
  patch.is32Bit = rec.is32Bit();
  patch.named = (rec.type & 0xfe) == NBKPAT;

  if (patch.named) {
    if (content.empty())
      return makeError("NBKPAT record is empty");
    patch.locationType = content[offset++];
    Expected<uint16_t> name = readIndex(content, offset);
    if (!name)
      return name.takeError();
    patch.targetIndex = *name;
  } else {
    Expected<uint16_t> segment = readIndex(content, offset);
    if (!segment)
      return segment.takeError();
    patch.targetIndex = *segment;
    if (offset >= content.size())
      return makeError("truncated BAKPAT location type");
    patch.locationType = content[offset++];
  }

  unsigned width = rec.is32Bit() ? 4 : 2;
  while (offset < content.size()) {
    if (offset + 2 * width > content.size())
      return makeError("truncated BAKPAT pair");
    uint32_t location = width == 4 ? read32le(content.data() + offset)
                                   : read16le(content.data() + offset);
    offset += width;
    uint32_t value = width == 4 ? read32le(content.data() + offset)
                                : read16le(content.data() + offset);
    offset += width;
    patch.patches.push_back({location, value});
  }
  backpatches.push_back(std::move(patch));
  return Error::success();
}

Error OMFObjectFile::parseRecord(const Record &rec) {
  if (Error e = validateRecord(rec))
    return e;

  switch (rec.type) {
  case THEADR:
  case LHEADR:
    return parseTHEADR(rec);
  case LNAMES:
  case LLNAMES:
    return parseLNAMES(rec);
  case SEGDEF:
  case SEGDEF32:
    return parseSEGDEF(rec);
  case GRPDEF:
    return parseGRPDEF(rec);
  case PUBDEF:
  case PUBDEF32:
  case LPUBDEF:
  case LPUBDEF32:
    return parsePUBDEF(rec);
  case EXTDEF:
  case LEXTDEF:
  case LEXTDEF32:
    return parseEXTDEF(rec);
  case COMDEF:
  case LCOMDEF:
    return parseCOMDEF(rec);
  case CEXTDEF:
    return parseCEXTDEF(rec);
  case LEDATA:
  case LEDATA32:
    return parseLEDATA(rec);
  case LIDATA:
  case LIDATA32:
    return parseLIDATA(rec);
  case COMDAT:
  case COMDAT32:
    return parseCOMDAT(rec);
  case FIXUPP:
  case FIXUPP32:
    return parseFIXUPP(rec);
  case COMENT:
    return parseCOMENT(rec);
  case ALIAS:
    return parseALIAS(rec);
  case BAKPAT:
  case BAKPAT32:
  case NBKPAT:
  case NBKPAT32:
    return parseBAKPAT(rec);

  // Known metadata and debug records do not affect linking.
  case MODEND:
  case MODEND32:
  case TYPDEF:
  case LOCSYM:
  case LINNUM:
  case LINNUM32:
  case LINSYM:
  case LINSYM32:
  case DEBSYM:
  case VERNUM:
  case VENDEXT:
    return Error::success();

  // These are physical-load or library-internal records and are not valid as
  // relocatable logical content inside an object module handled by this parser.
  case PEDATA:
  case PIDATA:
  case RHEADR:
  case REGINT:
  case REDATA:
  case RIDATA:
  case OVLDEF:
  case ENDREC:
  case BLKDEF:
  case BLKEND:
  case LIBHED:
  case LIBNAM:
  case LIBLOC:
  case LIBDIC:
  case LIBHDR:
  case LIBEND:
    return makeError("unsupported non-relocatable OMF record type 0x" +
                     utohexstr(rec.type));
  }
  return makeError("unknown OMF record type 0x" + utohexstr(rec.type));
}

Error OMFObjectFile::parse(MemoryBufferRef buf) {
  buffer = buf;
  ArrayRef<uint8_t> data = arrayRefFromStringRef(buf.getBuffer());

  lnames.push_back("");
  segdefs.push_back(SegdefEntry{});
  grpdefs.push_back(GrpdefEntry{});
  comdats.push_back(ComdatRecord{});

  size_t position = 0;
  bool sawHeader = false;
  bool sawEnd = false;
  while (position < data.size()) {
    if (position + 3 > data.size())
      return makeError("truncated OMF record header at offset " +
                       Twine(position));
    size_t recordOffset = position;
    uint8_t type = data[position];
    uint16_t length = read16le(data.data() + position + 1);
    position += 3;
    if (length == 0)
      return makeError("zero-length OMF record at offset " +
                       Twine(recordOffset));
    if (position + length > data.size())
      return makeError("OMF record at offset " + Twine(recordOffset) +
                       " extends past end of file");

    Record record{type, data.slice(position, length), recordOffset};
    position += length;
    if (!sawHeader) {
      if (type != THEADR && type != LHEADR)
        return makeError("OMF object does not start with THEADR/LHEADR");
      sawHeader = true;
    }
    if (Error e = parseRecord(record))
      return e;
    if ((type & 0xfe) == MODEND) {
      sawEnd = true;
      break;
    }
  }

  if (!sawHeader)
    return makeError("empty OMF object");
  if (!sawEnd)
    return makeError("OMF object has no MODEND record");
  return Error::success();
}

Expected<std::unique_ptr<OMFObjectFile>>
OMFObjectFile::create(MemoryBufferRef buf) {
  std::unique_ptr<OMFObjectFile> object(new OMFObjectFile());
  if (Error error = object->parse(buf))
    return std::move(error);
  return std::move(object);
}

bool llvm::object::omf::isOMFLibrary(MemoryBufferRef buf) {
  ArrayRef<uint8_t> data = arrayRefFromStringRef(buf.getBuffer());
  return recordFits(data, 0) && data[0] == LIBHDR;
}

Error OMFLibraryReader::parse(MemoryBufferRef buf) {
  buffer = buf;
  ArrayRef<uint8_t> data = arrayRefFromStringRef(buf.getBuffer());
  if (!recordFits(data, 0) || data[0] != LIBHDR)
    return makeError("not an OMF library");

  uint16_t headerLength = read16le(data.data() + 1);
  size_t headerSize = 3 + static_cast<size_t>(headerLength);
  if (headerSize > std::numeric_limits<uint16_t>::max())
    return makeError("OMF library page size exceeds 16 bits");
  pageSize = headerSize;
  if (!pageSize)
    return makeError("OMF library page size is zero");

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
      size_t next = alignTo(position + 1, pageSize);
      if (next <= position)
        break;
      position = next;
      continue;
    }

    size_t start = position;
    bool sawEnd = false;
    while (position < end) {
      if (!recordFits(data, position))
        return makeError("truncated OMF library member at offset " +
                         Twine(start));
      uint8_t type = data[position];
      uint16_t length = read16le(data.data() + position + 1);
      position += 3 + static_cast<size_t>(length);
      if ((type & 0xfe) == MODEND) {
        sawEnd = true;
        break;
      }
    }
    if (!sawEnd)
      return makeError("OMF library member has no MODEND at offset " +
                       Twine(start));

    StringRef bytes(reinterpret_cast<const char *>(data.data() + start),
                    position - start);
    members.push_back(
        {MemoryBufferRef(bytes, buf.getBufferIdentifier()), start});
    position = alignTo(position, pageSize);
  }
  return Error::success();
}

Expected<std::unique_ptr<OMFLibraryReader>>
OMFLibraryReader::create(MemoryBufferRef buf) {
  std::unique_ptr<OMFLibraryReader> reader(new OMFLibraryReader());
  if (Error error = reader->parse(buf))
    return std::move(error);
  return std::move(reader);
}
