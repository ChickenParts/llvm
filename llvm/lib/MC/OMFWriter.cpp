//===- OMFWriter.cpp - OMF object file writer -----------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Writer for Intel/Microsoft Object Module Format (OMF) object files.
// Produces 16-bit OMF files compatible with Watcom wlink, Microsoft LINK,
// Borland TLINK, and other DOS-era linkers.
//
// OMF record format:
//   type:u8, length:u16le, data[length-1], checksum:u8
//   Checksum = negated sum of all bytes (type + length bytes + data), or 0.
//
//===----------------------------------------------------------------------===//

#include "llvm/MC/OMFWriter.h"
#include "llvm/Object/OMF.h"
#include "llvm/Support/Endian.h"
#include "llvm/Support/Error.h"

using namespace llvm;
using namespace llvm::object::omf;
using namespace llvm::support::endian;

/// Maximum data payload in a single LEDATA record.  The OMF spec allows
/// up to 1024 bytes of data per record (plus header overhead), but some
/// linkers are happier with smaller records.
static constexpr unsigned MaxLEDATASize = 1024;

//===----------------------------------------------------------------------===//
// Helper: encode an OMF index field (1 or 2 bytes)
//===----------------------------------------------------------------------===//
void OMFWriter::encodeIndex(SmallVectorImpl<uint8_t> &buf, uint16_t index) {
  if (index < 0x80) {
    buf.push_back(static_cast<uint8_t>(index));
  } else {
    // Two-byte form: high byte has bit 7 set, contains upper 7 bits.
    buf.push_back(static_cast<uint8_t>(0x80 | ((index >> 8) & 0x7F)));
    buf.push_back(static_cast<uint8_t>(index & 0xFF));
  }
}

//===----------------------------------------------------------------------===//
// Helper: encode a length-prefixed string
//===----------------------------------------------------------------------===//
void OMFWriter::encodeString(SmallVectorImpl<uint8_t> &buf, StringRef s) {
  assert(s.size() <= 255 && "OMF string too long");
  buf.push_back(static_cast<uint8_t>(s.size()));
  buf.append(s.bytes_begin(), s.bytes_end());
}

//===----------------------------------------------------------------------===//
// Helper: write a complete OMF record with checksum
//===----------------------------------------------------------------------===//
void OMFWriter::writeRecord(raw_ostream &OS, uint8_t type,
                            ArrayRef<uint8_t> data) {
  // Length field includes the data bytes plus the checksum byte.
  uint16_t length = static_cast<uint16_t>(data.size() + 1);

  // Compute checksum: negate sum of type + length_lo + length_hi + data bytes.
  uint8_t sum = type;
  sum += static_cast<uint8_t>(length & 0xFF);
  sum += static_cast<uint8_t>((length >> 8) & 0xFF);
  for (uint8_t b : data)
    sum += b;
  uint8_t checksum = static_cast<uint8_t>(0 - sum);

  // Write: type, length (LE16), data, checksum.
  OS.write(static_cast<char>(type));
  uint8_t lenBytes[2];
  write16le(lenBytes, length);
  OS.write(reinterpret_cast<char *>(lenBytes), 2);
  OS.write(reinterpret_cast<const char *>(data.data()), data.size());
  OS.write(static_cast<char>(checksum));
}

//===----------------------------------------------------------------------===//
// Name management
//===----------------------------------------------------------------------===//
unsigned OMFWriter::getOrAddName(StringRef name) {
  // Linear search is fine for the small number of names we expect.
  for (unsigned i = 0; i < lnames.size(); ++i)
    if (lnames[i] == name)
      return i;
  lnames.push_back(name.str());
  return lnames.size() - 1;
}

//===----------------------------------------------------------------------===//
// Public API: addSegment
//===----------------------------------------------------------------------===//
unsigned OMFWriter::addSegment(StringRef name, StringRef className,
                               ArrayRef<uint8_t> data, uint8_t alignment,
                               uint8_t combination) {
  SegmentInfo seg;
  seg.nameIndex = getOrAddName(name);
  seg.classIndex = getOrAddName(className);
  seg.overlayIndex = 0; // always ""
  seg.data.assign(data.begin(), data.end());
  seg.length = data.size();
  seg.alignment = alignment;
  seg.combination = combination;
  seg.use32 = false;
  segments.push_back(seg);
  return segments.size(); // 1-based
}

unsigned OMFWriter::addUninitializedSegment(StringRef name,
                                             StringRef className,
                                             uint32_t length,
                                             uint8_t alignment,
                                             uint8_t combination) {
  SegmentInfo seg;
  seg.nameIndex = getOrAddName(name);
  seg.classIndex = getOrAddName(className);
  seg.overlayIndex = 0;
  seg.length = length;
  seg.alignment = alignment;
  seg.combination = combination;
  seg.use32 = false;
  segments.push_back(std::move(seg));
  return segments.size();
}

//===----------------------------------------------------------------------===//
// Public API: addGroup
//===----------------------------------------------------------------------===//
unsigned OMFWriter::addGroup(StringRef name, ArrayRef<unsigned> segIndices) {
  GroupInfo grp;
  grp.nameIndex = getOrAddName(name);
  grp.segIndices.assign(segIndices.begin(), segIndices.end());
  groups.push_back(std::move(grp));
  return groups.size(); // 1-based
}

//===----------------------------------------------------------------------===//
// Public API: addPublicSymbol
//===----------------------------------------------------------------------===//
void OMFWriter::addPublicSymbol(StringRef name, unsigned segIndex,
                                uint16_t offset, unsigned grpIndex) {
  PubSymbol sym;
  sym.name = name.str();
  sym.segIndex = segIndex;
  sym.grpIndex = grpIndex;
  sym.offset = offset;
  pubSymbols.push_back(std::move(sym));
}

//===----------------------------------------------------------------------===//
// Public API: addExternalSymbol
//===----------------------------------------------------------------------===//
unsigned OMFWriter::addExternalSymbol(StringRef name) {
  ExtSymbol sym;
  sym.name = name.str();
  extSymbols.push_back(std::move(sym));
  return extSymbols.size(); // 1-based
}

//===----------------------------------------------------------------------===//
// Public API: addFixup
//===----------------------------------------------------------------------===//
void OMFWriter::addFixup(const WriterFixup &fixup) {
  fixups.push_back(fixup);
}

//===----------------------------------------------------------------------===//
// Public API: setEntryPoint
//===----------------------------------------------------------------------===//
void OMFWriter::setEntryPoint(unsigned segIndex, uint16_t offset) {
  hasEntryPoint = true;
  entrySegIndex = segIndex;
  entryOffset = offset;
}

//===----------------------------------------------------------------------===//
// Record writers
//===----------------------------------------------------------------------===//

void OMFWriter::writeTHEADR(raw_ostream &OS) {
  SmallVector<uint8_t, 64> buf;
  encodeString(buf, moduleName);
  writeRecord(OS, THEADR, buf);
}

void OMFWriter::writeLNAMES(raw_ostream &OS) {
  // LNAMES indices are 1-based in OMF.  We keep a dummy "" at internal
  // index 0 so getOrAddName returns usable 1-based indices, but we must
  // NOT emit that dummy into the on-wire record.
  SmallVector<uint8_t, 256> buf;
  for (size_t i = 1; i < lnames.size(); ++i)
    encodeString(buf, lnames[i]);
  writeRecord(OS, LNAMES, buf);
}

void OMFWriter::writeSEGDEFs(raw_ostream &OS) {
  for (const auto &seg : segments) {
    SmallVector<uint8_t, 16> buf;

    // ACBP byte:
    //   bits 7-5: alignment
    //   bits 4-2: combination
    //   bit 1:    big (segment = 64KB)
    //   bit 0:    use32 (P bit)
    uint8_t acbp = 0;
    acbp |= (seg.alignment & 0x07) << 5;
    acbp |= (seg.combination & 0x07) << 2;
    // Big bit: set if segment is exactly 64KB (length field = 0).
    bool big = (seg.length == 0x10000);
    if (big)
      acbp |= 0x02;
    if (seg.use32)
      acbp |= 0x01;
    buf.push_back(acbp);

    // Segment length (16-bit).
    uint16_t segLen = big ? 0 : static_cast<uint16_t>(seg.length);
    uint8_t lenBytes[2];
    write16le(lenBytes, segLen);
    buf.push_back(lenBytes[0]);
    buf.push_back(lenBytes[1]);

    // Name, class, overlay indices.
    encodeIndex(buf, static_cast<uint16_t>(seg.nameIndex));
    encodeIndex(buf, static_cast<uint16_t>(seg.classIndex));
    encodeIndex(buf, static_cast<uint16_t>(seg.overlayIndex));

    writeRecord(OS, SEGDEF, buf);
  }
}

void OMFWriter::writeGRPDEFs(raw_ostream &OS) {
  for (const auto &grp : groups) {
    SmallVector<uint8_t, 32> buf;
    encodeIndex(buf, static_cast<uint16_t>(grp.nameIndex));
    for (unsigned segIdx : grp.segIndices) {
      buf.push_back(0xFF); // Descriptor type: always 0xFF for segment index
      encodeIndex(buf, static_cast<uint16_t>(segIdx));
    }
    writeRecord(OS, GRPDEF, buf);
  }
}

void OMFWriter::writePUBDEFs(raw_ostream &OS) {
  if (pubSymbols.empty())
    return;

  // Group public symbols by (grpIndex, segIndex) since each PUBDEF record
  // has a single group/segment header.
  // For MVP, just emit one PUBDEF per unique (grp, seg) pair.
  struct Key {
    unsigned grpIndex;
    unsigned segIndex;
    bool operator==(const Key &o) const {
      return grpIndex == o.grpIndex && segIndex == o.segIndex;
    }
  };

  SmallVector<Key, 4> keys;
  for (const auto &sym : pubSymbols) {
    Key k{sym.grpIndex, sym.segIndex};
    bool found = false;
    for (const auto &existing : keys)
      if (existing == k) { found = true; break; }
    if (!found)
      keys.push_back(k);
  }

  for (const auto &key : keys) {
    SmallVector<uint8_t, 256> buf;
    encodeIndex(buf, static_cast<uint16_t>(key.grpIndex));
    encodeIndex(buf, static_cast<uint16_t>(key.segIndex));
    // If segIndex == 0, a base frame word follows. We don't support that case.

    for (const auto &sym : pubSymbols) {
      if (sym.grpIndex != key.grpIndex || sym.segIndex != key.segIndex)
        continue;
      encodeString(buf, sym.name);
      uint8_t ofsBytes[2];
      write16le(ofsBytes, sym.offset);
      buf.push_back(ofsBytes[0]);
      buf.push_back(ofsBytes[1]);
      encodeIndex(buf, 0); // Type index = 0
    }

    writeRecord(OS, PUBDEF, buf);
  }
}

void OMFWriter::writeEXTDEFs(raw_ostream &OS) {
  if (extSymbols.empty())
    return;

  SmallVector<uint8_t, 256> buf;
  for (const auto &sym : extSymbols) {
    encodeString(buf, sym.name);
    encodeIndex(buf, 0); // Type index = 0
  }
  writeRecord(OS, EXTDEF, buf);
}

void OMFWriter::writeLEDATAandFIXUPP(raw_ostream &OS) {
  for (unsigned si = 0; si < segments.size(); ++si) {
    const auto &seg = segments[si];
    unsigned segIdx = si + 1; // 1-based

    if (seg.data.empty())
      continue;

    // Split data into chunks of MaxLEDATASize bytes.
    size_t dataSize = seg.data.size();
    for (size_t offset = 0; offset < dataSize; offset += MaxLEDATASize) {
      size_t chunkSize = std::min<size_t>(MaxLEDATASize, dataSize - offset);

      // Build LEDATA record.
      SmallVector<uint8_t, 1040> buf;
      encodeIndex(buf, static_cast<uint16_t>(segIdx));
      uint8_t ofsBytes[2];
      write16le(ofsBytes, static_cast<uint16_t>(offset));
      buf.push_back(ofsBytes[0]);
      buf.push_back(ofsBytes[1]);
      buf.append(seg.data.data() + offset,
                 seg.data.data() + offset + chunkSize);

      writeRecord(OS, LEDATA, buf);

      // Collect fixups that fall within this LEDATA chunk.
      SmallVector<uint8_t, 128> fixBuf;
      for (const auto &fix : fixups) {
        if (fix.segIndex != segIdx)
          continue;
        // The fixup's dataOffset is relative to the segment start.
        // Check if it falls within this LEDATA chunk.
        if (fix.dataOffset < offset ||
            fix.dataOffset >= offset + chunkSize)
          continue;

        // Offset within this LEDATA record's data portion.
        uint16_t recordOffset = static_cast<uint16_t>(fix.dataOffset - offset);

        // Locat word (big-endian within the record):
        //   bit 15 = 1 (FIXUP, not THREAD)
        //   bit 14 = M (0 = self-relative, 1 = segment-relative)
        //   bits 13-10 = location type (4 bits)
        //   bits 9-0 = data record offset (10 bits)
        uint16_t locat = 0x8000; // bit 15 = 1
        if (!fix.selfRelative)
          locat |= 0x4000; // M=1 = segment-relative
        locat |= (static_cast<uint16_t>(fix.locationType) & 0x0F) << 10;
        locat |= recordOffset & 0x03FF;

        // Locat is stored big-endian (high byte first).
        fixBuf.push_back(static_cast<uint8_t>((locat >> 8) & 0xFF));
        fixBuf.push_back(static_cast<uint8_t>(locat & 0xFF));

        // Fix Data byte:
        //   bit 7: F (0 = frame given by field)
        //   bits 6-4: Frame method (we use frame=target's segment method)
        //   bit 3: T (0 = target given by field)
        //   bit 2: P (0 = displacement present, 1 = no displacement)
        //   bits 1-0: Target method low 2 bits
        uint8_t targetMethodLow = fix.targetMethod & 0x03;
        bool noDisp = (fix.targetMethod >= 4); // methods 4-6 = no displacement
        uint8_t frameMethod;
        // Use "frame determined by target" (method 4 in the frame field
        // encoding is "frame = target segment"). We encode frame method = 4
        // which means frame = same as target's segment. But the actual frame
        // field in fixData uses method 1 (frame = target index) or we can
        // use a simpler approach: frame = target.
        //
        // For segment targets, use frame method 0 (frame = SEGDEF).
        // For external targets, use frame method 2 (frame = EXTDEF).
        // For group targets, use frame method 1 (frame = GRPDEF).
        if (fix.targetMethod == FIXTGT_EXTIDX ||
            fix.targetMethod == FIXTGT_EXTIDX_NODISP)
          frameMethod = 2; // Frame = EXTDEF
        else if (fix.targetMethod == FIXTGT_GRPIDX ||
                 fix.targetMethod == FIXTGT_GRPIDX_NODISP)
          frameMethod = 1; // Frame = GRPDEF
        else
          frameMethod = 0; // Frame = SEGDEF

        uint8_t fixData = 0;
        fixData |= (frameMethod & 0x07) << 4;
        if (noDisp)
          fixData |= 0x04; // P=1
        fixData |= targetMethodLow;
        fixBuf.push_back(fixData);

        // Frame index (for frame methods 0-2).
        encodeIndex(fixBuf, fix.targetIndex);

        // Target index.
        encodeIndex(fixBuf, fix.targetIndex);

        // Displacement (16-bit, only if P=0).
        if (!noDisp) {
          uint8_t dispBytes[2];
          write16le(dispBytes, static_cast<uint16_t>(fix.displacement));
          fixBuf.push_back(dispBytes[0]);
          fixBuf.push_back(dispBytes[1]);
        }
      }

      // If there are fixups, write FIXUPP immediately after LEDATA.
      if (!fixBuf.empty())
        writeRecord(OS, FIXUPP, fixBuf);
    }
  }
}

void OMFWriter::writeMODEND(raw_ostream &OS) {
  SmallVector<uint8_t, 8> buf;
  if (hasEntryPoint) {
    // Module type: 0xC1 = main module with start address, logical start.
    // Actually the standard encoding:
    //   bit 7: 1 = main module
    //   bit 6: 1 = start address present
    //   bit 0: 1 = logical start address (vs physical)
    buf.push_back(0xC1);

    // Fix Data byte for start address:
    //   Frame = segment (method 0), Target = segment (method 0, no disp)
    // Frame method 0, Target method 0 with P=1 (no displacement).
    uint8_t fixData = 0;
    fixData |= (0 & 0x07) << 4; // Frame method 0 = SEGDEF
    fixData |= 0x04;            // P=1 = no displacement
    fixData |= 0x00;            // Target method 0 = SEGDEF
    buf.push_back(fixData);

    // Frame index = segment index.
    encodeIndex(buf, static_cast<uint16_t>(entrySegIndex));
    // Target index = segment index.
    encodeIndex(buf, static_cast<uint16_t>(entrySegIndex));
    // Entry offset.
    uint8_t ofsBytes[2];
    write16le(ofsBytes, entryOffset);
    buf.push_back(ofsBytes[0]);
    buf.push_back(ofsBytes[1]);
  } else {
    buf.push_back(0x00); // Non-main module, no start address.
  }
  writeRecord(OS, MODEND, buf);
}

//===----------------------------------------------------------------------===//
// Public API: write
//===----------------------------------------------------------------------===//
Error OMFWriter::write(raw_ostream &OS) {
  auto stringTooLong = [](StringRef S) { return S.size() > UINT8_MAX; };
  if (stringTooLong(moduleName))
    return make_error<StringError>("OMF module name exceeds 255 bytes",
                                   inconvertibleErrorCode());
  for (StringRef Name : lnames)
    if (stringTooLong(Name))
      return make_error<StringError>("OMF logical name exceeds 255 bytes",
                                     inconvertibleErrorCode());
  for (const auto &Sym : pubSymbols)
    if (stringTooLong(Sym.name))
      return make_error<StringError>("OMF public symbol exceeds 255 bytes",
                                     inconvertibleErrorCode());
  for (const auto &Sym : extSymbols)
    if (stringTooLong(Sym.name))
      return make_error<StringError>("OMF external symbol exceeds 255 bytes",
                                     inconvertibleErrorCode());

  for (const auto &Fix : fixups)
    if (Fix.displacement < -32768 || Fix.displacement > 65535)
      return make_error<StringError>(
          "OMF fixup displacement exceeds the 16-bit field",
          inconvertibleErrorCode());

  for (const auto &seg : segments) {
    if (seg.length > 0x10000)
      return make_error<StringError>(
          "OMF segment too large (max 64KB for 16-bit)",
          inconvertibleErrorCode());
    if (seg.data.size() > seg.length)
      return make_error<StringError>(
          "OMF initialized data exceeds segment length",
          inconvertibleErrorCode());
  }

  writeTHEADR(OS);
  writeLNAMES(OS);
  writeSEGDEFs(OS);
  writeGRPDEFs(OS);
  writeEXTDEFs(OS);
  writePUBDEFs(OS);
  writeLEDATAandFIXUPP(OS);
  writeMODEND(OS);

  return Error::success();
}
