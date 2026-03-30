//===- MZObjectFile.h - MZ EXE object file reader ---------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Declares the MZObjectFile class for reading DOS MZ EXE files.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_OBJECT_MZOBJECTFILE_H
#define LLVM_OBJECT_MZOBJECTFILE_H

#include "llvm/Object/ObjectFile.h"
#include "llvm/Support/Compiler.h"
#include "llvm/TargetParser/SubtargetFeature.h"

namespace llvm {
namespace object {

/// MZ relocation table entry.
struct MZRelocation {
  uint16_t offset;
  uint16_t segment;
};

/// Reader for DOS MZ EXE files.
///
/// Presents the MZ executable as a single .text section containing the
/// program image (everything after the MZ header). Relocations from the
/// MZ relocation table are exposed as well.
class LLVM_ABI MZObjectFile : public ObjectFile {
public:
  MZObjectFile(MemoryBufferRef Object, Error &Err);

  static bool classof(const Binary *V) { return V->isMZ(); }

  // ObjectFile interface.
  section_iterator section_begin() const override;
  section_iterator section_end() const override;

  uint8_t getBytesInAddress() const override { return 2; }
  StringRef getFileFormatName() const override { return "MZ-DOS"; }
  Triple::ArchType getArch() const override { return Triple::x86; }
  Triple::OSType getOS() const override { return Triple::UnknownOS; }
  Expected<SubtargetFeatures> getFeatures() const override {
    return SubtargetFeatures();
  }
  bool isRelocatableObject() const override { return false; }
  bool is64Bit() const override { return false; }

  Expected<uint64_t> getStartAddress() const override;

  // Symbol iterators (MZ has no symbol table).
  void moveSymbolNext(DataRefImpl &Symb) const override;
  basic_symbol_iterator symbol_begin() const override;
  basic_symbol_iterator symbol_end() const override;

  /// Get the parsed MZ relocations.
  ArrayRef<MZRelocation> getMZRelocations() const { return Relocations; }

  /// Get the initial CS:IP values.
  uint16_t getInitCS() const { return InitCS; }
  uint16_t getInitIP() const { return InitIP; }
  uint16_t getInitSS() const { return InitSS; }
  uint16_t getInitSP() const { return InitSP; }

  /// Return true if the buffer looks like an MZ executable.
  static bool isMZFile(MemoryBufferRef Buf);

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

  // Parsed header fields.
  uint16_t InitCS = 0;
  uint16_t InitIP = 0;
  uint16_t InitSS = 0;
  uint16_t InitSP = 0;
  uint32_t HeaderSize = 0; // in bytes
  uint32_t ImageSize = 0;  // program image size after header

  SmallVector<MZRelocation, 16> Relocations;
};

} // namespace object
} // namespace llvm

#endif // LLVM_OBJECT_MZOBJECTFILE_H
