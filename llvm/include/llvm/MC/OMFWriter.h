//===- OMFWriter.h - OMF object file writer ---------------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Writer for Intel/Microsoft Object Module Format (OMF) object files (.obj).
// Produces 16-bit OMF files compatible with Watcom wlink, Microsoft LINK,
// Borland TLINK, and other DOS-era linkers.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_OBJECT_OMFWRITER_H
#define LLVM_OBJECT_OMFWRITER_H

#include "llvm/ADT/ArrayRef.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/ADT/StringRef.h"
#include "llvm/Support/Error.h"
#include "llvm/Support/raw_ostream.h"
#include <cstdint>
#include <string>
#include <vector>

namespace llvm {
namespace object {
namespace omf {

/// Fixup location types for FIXUPP records.
enum FixupLocationType : uint8_t {
  FIXLOC_LOBYTE = 0,    // Low byte
  FIXLOC_OFFSET16 = 1,  // 16-bit offset
  FIXLOC_BASE = 2,      // 16-bit segment/base
  FIXLOC_POINTER = 3,   // 16:16 far pointer
  FIXLOC_HIBYTE = 4,    // High byte
  FIXLOC_OFFSET32 = 5,  // 32-bit offset (loader-resolved)
};

/// Fixup target methods.
enum FixupTargetMethod : uint8_t {
  FIXTGT_SEGIDX = 0,  // Target is a segment (with displacement)
  FIXTGT_GRPIDX = 1,  // Target is a group (with displacement)
  FIXTGT_EXTIDX = 2,  // Target is an external symbol (with displacement)
  FIXTGT_SEGIDX_NODISP = 4, // Segment, no displacement
  FIXTGT_GRPIDX_NODISP = 5, // Group, no displacement
  FIXTGT_EXTIDX_NODISP = 6, // External, no displacement
};

/// A fixup to be emitted in a FIXUPP record.
struct WriterFixup {
  unsigned segIndex;       // 1-based segment this fixup is in
  uint16_t dataOffset;     // Offset within the LEDATA record's data
  uint8_t locationType;    // FixupLocationType
  bool selfRelative;       // true = self-relative (IP-relative)
  uint8_t targetMethod;    // FixupTargetMethod
  uint16_t targetIndex;    // Index of target (segment/group/external, 1-based)
  int32_t displacement;    // Target displacement before 16-bit encoding
};

/// Segment alignment values for the ACBP byte.
enum SegmentAlignment : uint8_t {
  SEGATTR_ABS = 0,         // Absolute segment
  SEGATTR_BYTE = 1,        // Byte-aligned
  SEGATTR_WORD = 2,        // Word-aligned (2 bytes)
  SEGATTR_PARA = 3,        // Paragraph-aligned (16 bytes)
  SEGATTR_PAGE = 4,        // Page-aligned (256 bytes)
  SEGATTR_DWORD = 5,       // Dword-aligned (4 bytes)
};

/// Segment combination attributes for the ACBP byte.
enum SegmentCombination : uint8_t {
  SEGCOMB_PRIVATE = 0,     // Private (not combinable)
  SEGCOMB_PUBLIC = 2,      // Public (combinable, concatenated)
  SEGCOMB_STACK = 5,       // Stack (combined by overlay)
  SEGCOMB_COMMON = 6,      // Common (overlaid)
};

/// A segment to be written.
struct WriterSegment {
  std::string name;
  std::string className;
  ArrayRef<uint8_t> data;
  uint8_t alignment = SEGATTR_PARA;
  uint8_t combination = SEGCOMB_PUBLIC;
  bool use32 = false;
};

/// OMF object file writer.
///
/// Build up segments, symbols, fixups, and groups, then call write() to emit
/// the complete OMF object file.
class OMFWriter {
public:
  /// Set the module name (appears in THEADR record).
  void setModuleName(StringRef name) { moduleName = name.str(); }

  /// Add a segment and return its 1-based index.
  unsigned addSegment(StringRef name, StringRef className,
                       ArrayRef<uint8_t> data,
                       uint8_t alignment = SEGATTR_PARA,
                       uint8_t combination = SEGCOMB_PUBLIC);

  /// Add an uninitialized segment. SEGDEF records its logical length, but no
  /// LEDATA records are emitted. This is the OMF representation of BSS.
  unsigned addUninitializedSegment(
      StringRef name, StringRef className, uint32_t length,
      uint8_t alignment = SEGATTR_PARA,
      uint8_t combination = SEGCOMB_PUBLIC);

  /// Add a group containing the given segment indices (1-based).
  /// Returns the 1-based group index.
  unsigned addGroup(StringRef name, ArrayRef<unsigned> segIndices);

  /// Add a public (exported) symbol.
  void addPublicSymbol(StringRef name, unsigned segIndex, uint16_t offset,
                       unsigned grpIndex = 0);

  /// Add an external (imported) symbol. Returns the 1-based external index.
  unsigned addExternalSymbol(StringRef name);

  /// Add a fixup record.
  void addFixup(const WriterFixup &fixup);

  /// Set the module entry point.
  void setEntryPoint(unsigned segIndex, uint16_t offset);

  /// Write the complete OMF object to the given stream.
  Error write(raw_ostream &OS);

private:
  // Internal name management
  unsigned getOrAddName(StringRef name);

  // Record writing helpers
  void writeRecord(raw_ostream &OS, uint8_t type,
                   ArrayRef<uint8_t> data);
  void writeTHEADR(raw_ostream &OS);
  void writeLNAMES(raw_ostream &OS);
  void writeSEGDEFs(raw_ostream &OS);
  void writeGRPDEFs(raw_ostream &OS);
  void writePUBDEFs(raw_ostream &OS);
  void writeEXTDEFs(raw_ostream &OS);
  void writeLEDATAandFIXUPP(raw_ostream &OS);
  void writeMODEND(raw_ostream &OS);

  // Encode an OMF index (1 or 2 bytes).
  static void encodeIndex(SmallVectorImpl<uint8_t> &buf, uint16_t index);
  // Encode a length-prefixed string.
  static void encodeString(SmallVectorImpl<uint8_t> &buf, StringRef s);

  std::string moduleName = "noname";

  // LNAMES table. Index 0 is always "".
  std::vector<std::string> lnames = {""};

  struct SegmentInfo {
    unsigned nameIndex;    // Index into lnames
    unsigned classIndex;   // Index into lnames
    unsigned overlayIndex; // Index into lnames (always 0 = "")
    SmallVector<uint8_t, 0> data;
    uint32_t length;
    uint8_t alignment;
    uint8_t combination;
    bool use32;
  };
  std::vector<SegmentInfo> segments; // 0-based internally, 1-based externally

  struct GroupInfo {
    unsigned nameIndex;
    SmallVector<unsigned, 4> segIndices; // 1-based segment indices
  };
  std::vector<GroupInfo> groups;

  struct PubSymbol {
    std::string name;
    unsigned segIndex; // 1-based
    unsigned grpIndex; // 1-based (0 = no group)
    uint16_t offset;
  };
  std::vector<PubSymbol> pubSymbols;

  struct ExtSymbol {
    std::string name;
  };
  std::vector<ExtSymbol> extSymbols;

  std::vector<WriterFixup> fixups;

  bool hasEntryPoint = false;
  unsigned entrySegIndex = 0;
  uint16_t entryOffset = 0;
};

} // namespace omf
} // namespace object
} // namespace llvm

#endif // LLVM_OBJECT_OMFWRITER_H
