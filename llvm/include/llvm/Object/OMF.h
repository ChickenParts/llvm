//===- OMF.h - OMF object file format definitions ---------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Definitions for the Intel/Microsoft Object Module Format (OMF), used by
// 16-bit DOS compilers such as Watcom C, Borland C, and Microsoft C.
//
// Reference: "Tool Interface Standard (TIS) Object Module Format (OMF)"
//            and the Open Watcom documentation.
//
// This is a read-only MVP: enough to extract symbols and segment definitions
// from Watcom .obj files so LLD can see PUBDEF/EXTDEF symbols.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_OBJECT_OMF_H
#define LLVM_OBJECT_OMF_H

#include "llvm/ADT/ArrayRef.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/ADT/StringRef.h"
#include "llvm/Support/Error.h"
#include "llvm/Support/MemoryBufferRef.h"
#include <cstdint>
#include <string>
#include <vector>

namespace llvm {
namespace object {
namespace omf {

/// OMF record type codes.
/// Records with bit 0 set in the type byte use 32-bit fields (OMF-386
/// extensions); the base (even) value uses 16-bit fields.
enum RecordType : uint8_t {
  THEADR  = 0x80, // Translator header (module name)
  LHEADR  = 0x82, // Library module header
  COMENT  = 0x88, // Comment record
  MODEND  = 0x8A, // Module end (16-bit)
  MODEND32 = 0x8B, // Module end (32-bit)
  EXTDEF  = 0x8C, // External names definition
  PUBDEF  = 0x90, // Public names definition (16-bit)
  PUBDEF32 = 0x91, // Public names definition (32-bit)
  LNAMES  = 0x96, // List of names
  SEGDEF  = 0x98, // Segment definition (16-bit)
  SEGDEF32 = 0x99, // Segment definition (32-bit)
  GRPDEF  = 0x9A, // Group definition
  FIXUPP  = 0x9C, // Fixup record (16-bit)
  FIXUPP32 = 0x9D, // Fixup record (32-bit)
  LEDATA  = 0xA0, // Logical enumerated data (16-bit)
  LEDATA32 = 0xA1, // Logical enumerated data (32-bit)
  LIDATA  = 0xA2, // Logical iterated data (16-bit)
  LIDATA32 = 0xA3, // Logical iterated data (32-bit)
  COMDEF  = 0xB0, // Communal names definition
  LEXTDEF = 0xB4, // Local external names definition
  LPUBDEF = 0xB6, // Local public names definition (16-bit)
  LPUBDEF32 = 0xB7, // Local public names definition (32-bit)
  COMDAT  = 0xC2, // Initialized communal data (16-bit)
  COMDAT32 = 0xC3, // Initialized communal data (32-bit)
  LIBHDR  = 0xF0, // Library header
  LIBEND  = 0xF1, // Library end
};

/// A raw OMF record as read from the file: type byte, 16-bit length, payload.
struct Record {
  uint8_t type;
  ArrayRef<uint8_t> data; // payload bytes (excluding type and length fields)

  /// The last byte of data is a checksum; content is data minus that byte.
  ArrayRef<uint8_t> content() const {
    if (data.empty())
      return data;
    return data.drop_back(1);
  }

  /// True if this is a 32-bit variant of the record type.
  bool is32Bit() const { return (type & 1) != 0 && type != THEADR; }
};

/// A public symbol from PUBDEF / LPUBDEF.
struct PubdefSymbol {
  std::string name;
  uint16_t segIndex;  // 1-based segment index (0 = absolute)
  uint16_t grpIndex;  // group index
  uint32_t offset;    // offset within segment
  uint8_t typeIndex;  // type index (usually 0)
};

/// An external symbol from EXTDEF / LEXTDEF.
struct ExtdefSymbol {
  std::string name;
  uint8_t typeIndex;
};

/// Segment definition from SEGDEF.
struct SegdefEntry {
  uint8_t alignment;   // ACBP alignment field (raw 3-bit value)
  uint8_t combination; // ACBP combination field
  bool big;            // 'B' bit: segment is exactly 64KB
  bool use32;          // 'P' bit: USE32 segment
  uint32_t length;
  uint16_t nameIndex;  // index into LNAMES
  uint16_t classIndex; // index into LNAMES
  uint16_t overlayIndex;
};

/// Logical enumerated data from LEDATA.
struct LedataRecord {
  uint16_t segIndex;
  uint32_t offset;
  ArrayRef<uint8_t> data;
};

/// Group definition from GRPDEF.
struct GrpdefEntry {
  uint16_t nameIndex; // index into LNAMES
  SmallVector<uint16_t, 4> segIndices; // segment indices in the group
};

/// Fixup entry from FIXUPP record.
///
/// Each fixup describes a patch to be applied to the most recent LEDATA/LIDATA
/// record.  The location type says how wide the patch is, the fix method says
/// whether it is self-relative (like a near CALL) or segment-relative, and the
/// target specification tells the linker which external, segment, or group
/// supplies the value.
struct OMFFixup {
  uint16_t locationOffset; // offset within the preceding LEDATA data
  uint8_t locationType;    // 0=lobyte, 1=offset, 2=base, 3=pointer,
                           // 4=hibyte, 5=offset32 (loader-resolved),
                           // 9=offset32, 11=pointer48
  bool isSelfRelative;     // M bit: true = self-relative, false = seg-relative
  uint8_t fixMethod;       // frame/target method from the Fix Data byte
  uint16_t targetIndex;    // index into segments/groups/externals
  int32_t displacement;    // target displacement (16- or 32-bit)
  size_t ledataIndex;      // index into ledataRecords this fixup applies to
};

/// Minimal OMF object file parser.
///
/// Reads an OMF .obj file and extracts names, segments, groups, and symbols.
/// This is enough for LLD to discover symbols from Watcom-compiled objects.
class OMFObjectFile {
public:
  /// Parse an OMF object from a memory buffer.
  static Expected<std::unique_ptr<OMFObjectFile>>
  create(MemoryBufferRef buf);

  /// Module name from THEADR record.
  StringRef getModuleName() const { return moduleName; }

  /// LNAMES table (1-based indexing; index 0 is "").
  ArrayRef<std::string> getLNames() const { return lnames; }

  /// Segment definitions (1-based indexing).
  ArrayRef<SegdefEntry> getSegdefs() const { return segdefs; }

  /// Group definitions (1-based indexing).
  ArrayRef<GrpdefEntry> getGrpdefs() const { return grpdefs; }

  /// Public (exported) symbols.
  ArrayRef<PubdefSymbol> getPubdefs() const { return pubdefs; }

  /// External (imported) symbols.
  ArrayRef<ExtdefSymbol> getExtdefs() const { return extdefs; }

  /// LEDATA records.
  ArrayRef<LedataRecord> getLedataRecords() const { return ledataRecords; }

  /// Fixup records (parsed from FIXUPP, each tied to a preceding LEDATA).
  ArrayRef<OMFFixup> getFixups() const { return fixups; }

private:
  OMFObjectFile() = default;

  Error parse(MemoryBufferRef buf);
  Error parseRecord(const Record &rec);
  Error parseTHEADR(const Record &rec);
  Error parseLNAMES(const Record &rec);
  Error parseSEGDEF(const Record &rec);
  Error parseGRPDEF(const Record &rec);
  Error parsePUBDEF(const Record &rec);
  Error parseEXTDEF(const Record &rec);
  Error parseLEDATA(const Record &rec);
  Error parseFIXUPP(const Record &rec);

  /// Read a length-prefixed string from data at the given offset.
  /// Advances offset past the string.
  static Expected<StringRef> readString(ArrayRef<uint8_t> data, size_t &offset);

  /// Read an OMF "index" field (1 or 2 bytes). Advances offset.
  static Expected<uint16_t> readIndex(ArrayRef<uint8_t> data, size_t &offset);

  std::string moduleName;
  std::vector<std::string> lnames;   // index 0 is ""
  std::vector<SegdefEntry> segdefs;  // index 0 is a dummy
  std::vector<GrpdefEntry> grpdefs;  // index 0 is a dummy
  std::vector<PubdefSymbol> pubdefs;
  std::vector<ExtdefSymbol> extdefs;
  std::vector<LedataRecord> ledataRecords;
  std::vector<OMFFixup> fixups;

  // Keep the memory buffer alive for ArrayRef<uint8_t> in LEDATA records.
  MemoryBufferRef buffer;
};

/// Return true if the buffer looks like an OMF object file.
/// Checks for a valid THEADR (0x80) or LHEADR (0x82) record at offset 0.
bool isOMF(MemoryBufferRef buf);

/// Return true if the buffer looks like an OMF library (.lib).
/// Checks for a LIBHDR record (0xF0) at offset 0.
bool isOMFLibrary(MemoryBufferRef buf);

/// A single member (object module) within an OMF library.
struct OMFLibraryMember {
  MemoryBufferRef buffer; // the module's byte range within the library
  size_t offset;          // byte offset of this module within the library
};

/// Reader for OMF .lib archive files (Watcom / Microsoft / Borland format).
///
/// An OMF library starts with a LIBHDR record (0xF0) that encodes the page
/// size and dictionary location.  Object modules are stored back-to-back,
/// each starting with a THEADR record and ending with a MODEND record,
/// padded to the page size boundary.
class OMFLibraryReader {
public:
  /// Parse the library header and enumerate all member modules.
  static Expected<std::unique_ptr<OMFLibraryReader>>
  create(MemoryBufferRef buf);

  /// The members (object modules) found in the library.
  ArrayRef<OMFLibraryMember> getMembers() const { return members; }

  /// Page size from the LIBHDR record.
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

#endif // LLVM_OBJECT_OMF_H
