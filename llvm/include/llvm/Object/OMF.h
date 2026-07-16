//===- OMF.h - OMF object file format definitions ---------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Definitions for Intel/Microsoft/TIS OMF-86 and OMF-386 object modules and
// libraries. The parser preserves enough record semantics for lossless
// inspection and for LLD to link Watcom, Microsoft/MASM, Borland and NASM OMF.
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
#include <cstddef>
#include <cstdint>
#include <string>
#include <utility>
#include <vector>

namespace llvm {
namespace object {
namespace omf {

enum RecordType : uint8_t {
  RHEADR = 0x6e,
  REGINT = 0x70,
  REDATA = 0x72,
  RIDATA = 0x74,
  OVLDEF = 0x76,
  ENDREC = 0x78,
  BLKDEF = 0x7a,
  BLKEND = 0x7c,
  DEBSYM = 0x7e,
  THEADR = 0x80,
  LHEADR = 0x82,
  PEDATA = 0x84,
  PIDATA = 0x86,
  COMENT = 0x88,
  MODEND = 0x8a,
  MODEND32 = 0x8b,
  EXTDEF = 0x8c,
  TYPDEF = 0x8e,
  PUBDEF = 0x90,
  PUBDEF32 = 0x91,
  LOCSYM = 0x92,
  LINNUM = 0x94,
  LINNUM32 = 0x95,
  LNAMES = 0x96,
  SEGDEF = 0x98,
  SEGDEF32 = 0x99,
  GRPDEF = 0x9a,
  FIXUPP = 0x9c,
  FIXUPP32 = 0x9d,
  LEDATA = 0xa0,
  LEDATA32 = 0xa1,
  LIDATA = 0xa2,
  LIDATA32 = 0xa3,
  LIBHED = 0xa4,
  LIBNAM = 0xa6,
  LIBLOC = 0xa8,
  LIBDIC = 0xaa,
  COMDEF = 0xb0,
  BAKPAT = 0xb2,
  BAKPAT32 = 0xb3,
  LEXTDEF = 0xb4,
  LEXTDEF32 = 0xb5,
  LPUBDEF = 0xb6,
  LPUBDEF32 = 0xb7,
  LCOMDEF = 0xb8,
  CEXTDEF = 0xbc,
  COMDAT = 0xc2,
  COMDAT32 = 0xc3,
  LINSYM = 0xc4,
  LINSYM32 = 0xc5,
  ALIAS = 0xc6,
  NBKPAT = 0xc8,
  NBKPAT32 = 0xc9,
  LLNAMES = 0xca,
  VERNUM = 0xcc,
  VENDEXT = 0xce,
  LIBHDR = 0xf0,
  LIBEND = 0xf1,
};

struct Record {
  uint8_t type = 0;
  ArrayRef<uint8_t> data;
  size_t fileOffset = 0;

  ArrayRef<uint8_t> content() const {
    return data.empty() ? data : data.drop_back();
  }
  bool is32Bit() const {
    switch (type) {
    case MODEND32:
    case PUBDEF32:
    case LINNUM32:
    case SEGDEF32:
    case FIXUPP32:
    case LEDATA32:
    case LIDATA32:
    case BAKPAT32:
    case LEXTDEF32:
    case LPUBDEF32:
    case COMDAT32:
    case LINSYM32:
    case NBKPAT32:
      return true;
    default:
      return false;
    }
  }
};

struct PubdefSymbol {
  std::string name;
  uint16_t segIndex = 0;
  uint16_t grpIndex = 0;
  uint16_t frame = 0;
  uint32_t offset = 0;
  uint16_t typeIndex = 0;
  bool isLocal = false;
};

enum class ExtdefKind : uint8_t {
  External,
  Communal,
  ComdatReference,
};

struct ExtdefSymbol {
  std::string name;
  uint16_t typeIndex = 0;
  ExtdefKind kind = ExtdefKind::External;
  bool isLocal = false;
  bool isFarCommunal = false;
  uint64_t size = 0;
};

struct SegdefEntry {
  uint8_t alignment = 0;
  uint8_t combination = 0;
  bool big = false;
  bool use32 = false;
  uint16_t absoluteFrame = 0;
  uint8_t absoluteOffset = 0;
  uint64_t length = 0;
  uint16_t nameIndex = 0;
  uint16_t classIndex = 0;
  uint16_t overlayIndex = 0;
  bool hasAccessAttribute = false;
  uint8_t accessAttribute = 0;
};

struct GrpdefEntry {
  uint16_t nameIndex = 0;
  SmallVector<uint16_t, 4> segIndices;
  SmallVector<uint16_t, 2> extIndices;
};

struct ComdatRecord {
  uint8_t flags = 0;
  uint8_t attributes = 0;
  uint8_t alignment = 0;
  uint32_t offset = 0;
  uint16_t typeIndex = 0;
  uint16_t publicNameIndex = 0;
  uint16_t baseGroupIndex = 0;
  uint16_t baseSegmentIndex = 0;
  uint16_t baseFrame = 0;
  bool is32Bit = false;
  bool iterated = false;
  bool continuation = false;
  bool isLocal = false;
};

struct LedataRecord {
  uint16_t segIndex = 0;
  uint32_t offset = 0;
  SmallVector<uint8_t, 0> data;
  // FIXUPP offsets for LEDATA are identity mappings. For LIDATA/iterated
  // COMDATs each source literal byte may appear at several expanded offsets.
  SmallVector<SmallVector<uint32_t, 2>, 0> sourceOffsets;
  bool iterated = false;
  uint16_t comdatIndex = 0;
};

struct AliasSymbol {
  std::string alias;
  std::string target;
};

struct WeakExternal {
  uint16_t weakIndex = 0;
  uint16_t defaultIndex = 0;
  bool lazy = false;
};

struct BackpatchRecord {
  uint8_t locationType = 0;
  bool is32Bit = false;
  bool named = false;
  uint16_t targetIndex = 0; // SEGDEF index or LNAMES index for NBKPAT.
  SmallVector<std::pair<uint32_t, uint32_t>, 4> patches;
};

struct OMFFixup {
  uint32_t locationOffset = 0;
  uint8_t locationType = 0;
  bool isSelfRelative = false;
  bool loaderResolved = false;
  uint8_t frameMethod = 6;
  uint16_t frameIndex = 0;
  uint8_t fixMethod = 0; // target method plus 4 when displacement is omitted
  uint8_t targetMethod = 0;
  uint16_t targetIndex = 0;
  bool noDisplacement = false;
  int32_t displacement = 0;
  size_t ledataIndex = 0;
};

class OMFObjectFile {
public:
  static Expected<std::unique_ptr<OMFObjectFile>>
  create(MemoryBufferRef buf);

  StringRef getModuleName() const { return moduleName; }
  ArrayRef<std::string> getLNames() const { return lnames; }
  ArrayRef<SegdefEntry> getSegdefs() const { return segdefs; }
  ArrayRef<GrpdefEntry> getGrpdefs() const { return grpdefs; }
  ArrayRef<PubdefSymbol> getPubdefs() const { return pubdefs; }
  ArrayRef<ExtdefSymbol> getExtdefs() const { return extdefs; }
  ArrayRef<ComdatRecord> getComdats() const { return comdats; }
  ArrayRef<LedataRecord> getLedataRecords() const { return ledataRecords; }
  ArrayRef<OMFFixup> getFixups() const { return fixups; }
  ArrayRef<AliasSymbol> getAliases() const { return aliases; }
  ArrayRef<WeakExternal> getWeakExternals() const { return weakExternals; }
  ArrayRef<BackpatchRecord> getBackpatches() const { return backpatches; }

private:
  struct ThreadEntry {
    uint8_t method = 0;
    uint16_t index = 0;
    bool valid = false;
  };

  OMFObjectFile() = default;

  Error parse(MemoryBufferRef buf);
  Error parseRecord(const Record &rec);
  Error parseTHEADR(const Record &rec);
  Error parseLNAMES(const Record &rec);
  Error parseSEGDEF(const Record &rec);
  Error parseGRPDEF(const Record &rec);
  Error parsePUBDEF(const Record &rec);
  Error parseEXTDEF(const Record &rec);
  Error parseCOMDEF(const Record &rec);
  Error parseCEXTDEF(const Record &rec);
  Error parseLEDATA(const Record &rec);
  Error parseLIDATA(const Record &rec);
  Error parseCOMDAT(const Record &rec);
  Error parseFIXUPP(const Record &rec);
  Error parseCOMENT(const Record &rec);
  Error parseALIAS(const Record &rec);
  Error parseBAKPAT(const Record &rec);

  Error expandIterated(ArrayRef<uint8_t> encoded, bool is32,
                       SmallVectorImpl<uint8_t> &output,
                       SmallVectorImpl<SmallVector<uint32_t, 2>> &mapping);
  Error expandIteratedBlock(
      ArrayRef<uint8_t> encoded, size_t &offset, bool is32, unsigned depth,
      SmallVectorImpl<uint8_t> &output,
      SmallVectorImpl<SmallVector<uint32_t, 2>> &mapping);

  static Expected<StringRef> readString(ArrayRef<uint8_t> data, size_t &offset);
  static Expected<uint16_t> readIndex(ArrayRef<uint8_t> data, size_t &offset);
  static Expected<uint64_t> readLeaf(ArrayRef<uint8_t> data, size_t &offset);
  static Error validateRecord(const Record &rec);

  std::string moduleName;
  std::vector<std::string> lnames;
  std::vector<SegdefEntry> segdefs;
  std::vector<GrpdefEntry> grpdefs;
  std::vector<PubdefSymbol> pubdefs;
  std::vector<ExtdefSymbol> extdefs;
  std::vector<ComdatRecord> comdats;
  std::vector<LedataRecord> ledataRecords;
  std::vector<OMFFixup> fixups;
  std::vector<AliasSymbol> aliases;
  std::vector<WeakExternal> weakExternals;
  std::vector<BackpatchRecord> backpatches;

  std::array<ThreadEntry, 4> frameThreads{};
  std::array<ThreadEntry, 4> targetThreads{};
  size_t lastDataRecord = static_cast<size_t>(-1);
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
  static Expected<std::unique_ptr<OMFLibraryReader>>
  create(MemoryBufferRef buf);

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

#endif // LLVM_OBJECT_OMF_H
