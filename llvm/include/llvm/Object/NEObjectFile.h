//===- NEObjectFile.h - NE (New Executable) reader --------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Declares the NEObjectFile class for reading 16-bit NE (New Executable)
// files used by Windows 3.x and OS/2 1.x.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_OBJECT_NEOBJECTFILE_H
#define LLVM_OBJECT_NEOBJECTFILE_H

#include "llvm/Object/ObjectFile.h"
#include "llvm/Support/Compiler.h"
#include "llvm/TargetParser/SubtargetFeature.h"

namespace llvm {
namespace object {

/// NE segment table entry as stored in the file.
struct NESegmentEntry {
  uint16_t fileOffset; // offset in file (in sectors; sector = 1 << alignShift)
  uint16_t length;     // length of segment in file (0 = 64KB)
  uint16_t flags;      // segment flags
  uint16_t minAllocSize; // minimum allocation size (0 = 64KB)
};

struct NERelocation {
  uint8_t sourceType, flags;
  uint16_t sourceOffset, target1, target2;
  StringRef module, procedure;
};

/// Parsed NE segment with resolved file offset and size.
struct NESegment {
  std::string name;    // generated name (.text0, .data0, etc.)
  uint32_t fileOffset; // absolute byte offset in file
  uint32_t fileSize;   // size in file
  uint32_t allocSize;  // allocation size in memory
  uint16_t flags;      // original flags word
  bool isCode;         // true if CODE segment
  SmallVector<NERelocation, 4> relocations;
};

// NE segment flags.
enum NESegmentFlags : uint16_t {
  NE_SEG_DATA = 0x0001, // 1 = DATA, 0 = CODE
  NE_SEG_MOVEABLE = 0x0010,
  NE_SEG_PRELOAD = 0x0040,
  NE_SEG_RELOCINFO = 0x0100,
  NE_SEG_DISCARD = 0x1000,
};

/// Reader for NE (New Executable) files.
///
/// NE files begin with an MZ DOS stub, followed by the NE header at the
/// offset specified at MZ offset 0x3C. The NE header signature is 'NE'
/// (0x454E).
///
/// Each segment in the NE segment table is exposed as a section.
class LLVM_ABI NEObjectFile : public ObjectFile {
public:
  NEObjectFile(MemoryBufferRef Object, Error &Err);

  static bool classof(const Binary *V) { return V->isNE(); }

  // ObjectFile interface.
  section_iterator section_begin() const override;
  section_iterator section_end() const override;

  uint8_t getBytesInAddress() const override { return 2; }
  StringRef getFileFormatName() const override { return "NE-Win16"; }
  Triple::ArchType getArch() const override { return Triple::x86; }
  Triple::OSType getOS() const override { return Triple::UnknownOS; }
  Expected<SubtargetFeatures> getFeatures() const override {
    return SubtargetFeatures();
  }
  bool isRelocatableObject() const override { return false; }
  bool is64Bit() const override { return false; }

  Expected<uint64_t> getStartAddress() const override;

  // Symbol iterators (NE has no debug symbols in MVP).
  void moveSymbolNext(DataRefImpl &Symb) const override;
  basic_symbol_iterator symbol_begin() const override;
  basic_symbol_iterator symbol_end() const override;

  /// Return true if this is an NE file (MZ stub + NE signature at e_lfanew).
  static bool isNEFile(MemoryBufferRef Buf);

  /// Get the parsed segments.
  ArrayRef<NESegment> getSegments() const { return Segments; }

  const NERelocation &getRelocation(DataRefImpl Rel) const {
    return Segments[Rel.d.a].relocations[Rel.d.b];
  }

  uint16_t getFlags() const { return Flags; }
  uint16_t getAutoDataSegment() const { return AutoData; }
  uint16_t getHeapSize() const { return HeapSize; }
  uint16_t getStackSize() const { return StackSize; }
  uint16_t getStackSS() const { return StackSS; }
  uint16_t getStackSP() const { return StackSP; }
  uint16_t getWindowsVersion() const { return WindowsVersion; }
  ArrayRef<StringRef> getImportModules() const { return ImportModules; }
  uint16_t getEntryCS() const { return EntryCS; }
  uint16_t getEntryIP() const { return EntryIP; }

private:
  // SymbolRef interface.
  Expected<StringRef> getSymbolName(DataRefImpl Symb) const override;
  Expected<uint64_t> getSymbolAddress(DataRefImpl Symb) const override;
  uint64_t getSymbolValueImpl(DataRefImpl Symb) const override;
  uint64_t getCommonSymbolSizeImpl(DataRefImpl Symb) const override;
  Expected<SymbolRef::Type> getSymbolType(DataRefImpl Symb) const override;
  Expected<section_iterator> getSymbolSection(DataRefImpl Symb) const override;
  Expected<uint32_t> getSymbolFlags(DataRefImpl Symb) const override;

  // SectionRef interface.
  void moveSectionNext(DataRefImpl &Sec) const override;
  Expected<StringRef> getSectionName(DataRefImpl Sec) const override;
  uint64_t getSectionAddress(DataRefImpl Sec) const override;
  uint64_t getSectionIndex(DataRefImpl Sec) const override;
  uint64_t getSectionSize(DataRefImpl Sec) const override;
  Expected<ArrayRef<uint8_t>>
  getSectionContents(DataRefImpl Sec) const override;
  uint64_t getSectionAlignment(DataRefImpl Sec) const override;
  bool isSectionCompressed(DataRefImpl Sec) const override;
  bool isSectionText(DataRefImpl Sec) const override;
  bool isSectionData(DataRefImpl Sec) const override;
  bool isSectionBSS(DataRefImpl Sec) const override;
  bool isSectionVirtual(DataRefImpl Sec) const override;
  relocation_iterator section_rel_begin(DataRefImpl Sec) const override;
  relocation_iterator section_rel_end(DataRefImpl Sec) const override;

  // RelocationRef interface.
  void moveRelocationNext(DataRefImpl &Rel) const override;
  uint64_t getRelocationOffset(DataRefImpl Rel) const override;
  symbol_iterator getRelocationSymbol(DataRefImpl Rel) const override;
  uint64_t getRelocationType(DataRefImpl Rel) const override;
  void getRelocationTypeName(DataRefImpl Rel,
                             SmallVectorImpl<char> &Result) const override;

  // NE header fields.
  uint16_t Flags = 0, AutoData = 0, HeapSize = 0, StackSize = 0;
  uint16_t StackSS = 0, StackSP = 0, WindowsVersion = 0;
  SmallVector<StringRef, 4> ImportModules;
  uint16_t EntryCS = 0;
  uint16_t EntryIP = 0;

  SmallVector<NESegment, 8> Segments;
};

} // namespace object
} // namespace llvm

#endif // LLVM_OBJECT_NEOBJECTFILE_H
