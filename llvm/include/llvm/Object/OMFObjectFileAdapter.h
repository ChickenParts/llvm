//===- OMFObjectFileAdapter.h - OMF as ObjectFile ---------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Wraps the OMFObjectFile parser as an llvm::object::ObjectFile so that
// llvm-objdump, llvm-readobj, and other tools can inspect OMF .obj files.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_OBJECT_OMFOBJECTFILEADAPTER_H
#define LLVM_OBJECT_OMFOBJECTFILEADAPTER_H

#include "llvm/Object/OMF.h"
#include "llvm/Object/ObjectFile.h"
#include "llvm/Support/Compiler.h"
#include "llvm/TargetParser/Triple.h"
#include <memory>
#include <vector>

namespace llvm {
namespace object {

class LLVM_ABI OMFObjectFileAdapter : public ObjectFile {
public:
  static Expected<std::unique_ptr<OMFObjectFileAdapter>>
  create(MemoryBufferRef Object);

  static inline bool classof(const Binary *V) { return V->isOMF(); }

  // ObjectFile interface.
  section_iterator section_begin() const override;
  section_iterator section_end() const override;

  uint8_t getBytesInAddress() const override;
  StringRef getFileFormatName() const override;
  Triple::ArchType getArch() const override;
  Expected<SubtargetFeatures> getFeatures() const override;
  Expected<uint64_t> getStartAddress() const override { return 0; }
  bool isRelocatableObject() const override { return true; }
  bool is64Bit() const override { return false; }

  /// Access the underlying OMF parser.
  const omf::OMFObjectFile &getOMF() const { return *OMF; }

private:
  OMFObjectFileAdapter(MemoryBufferRef Object,
                       std::unique_ptr<omf::OMFObjectFile> OMF);

  /// Precompute merged section data from LEDATA records.
  void buildSectionData();
  /// Precompute per-section fixup lists.
  void buildFixupMap();

  // SymbolicFile interface.
  void moveSymbolNext(DataRefImpl &Symb) const override;
  basic_symbol_iterator symbol_begin() const override;
  basic_symbol_iterator symbol_end() const override;
  Expected<uint32_t> getSymbolFlags(DataRefImpl Symb) const override;

  // Symbol details.
  Expected<StringRef> getSymbolName(DataRefImpl Symb) const override;
  Expected<uint64_t> getSymbolAddress(DataRefImpl Symb) const override;
  uint64_t getSymbolValueImpl(DataRefImpl Symb) const override;
  uint64_t getCommonSymbolSizeImpl(DataRefImpl Symb) const override;
  Expected<SymbolRef::Type> getSymbolType(DataRefImpl Symb) const override;
  Expected<section_iterator> getSymbolSection(DataRefImpl Symb) const override;

  // Section details.
  void moveSectionNext(DataRefImpl &Sec) const override;
  Expected<StringRef> getSectionName(DataRefImpl Sec) const override;
  uint64_t getSectionAddress(DataRefImpl Sec) const override;
  uint64_t getSectionIndex(DataRefImpl Sec) const override;
  uint64_t getSectionSize(DataRefImpl Sec) const override;
  Expected<ArrayRef<uint8_t>> getSectionContents(DataRefImpl Sec) const override;
  uint64_t getSectionAlignment(DataRefImpl Sec) const override;
  bool isSectionCompressed(DataRefImpl Sec) const override;
  bool isSectionText(DataRefImpl Sec) const override;
  bool isSectionData(DataRefImpl Sec) const override;
  bool isSectionBSS(DataRefImpl Sec) const override;
  bool isSectionVirtual(DataRefImpl Sec) const override;

  // Relocation details.
  relocation_iterator section_rel_begin(DataRefImpl Sec) const override;
  relocation_iterator section_rel_end(DataRefImpl Sec) const override;
  void moveRelocationNext(DataRefImpl &Rel) const override;
  uint64_t getRelocationOffset(DataRefImpl Rel) const override;
  symbol_iterator getRelocationSymbol(DataRefImpl Rel) const override;
  uint64_t getRelocationType(DataRefImpl Rel) const override;
  void getRelocationTypeName(DataRefImpl Rel,
                             SmallVectorImpl<char> &Result) const override;

  std::unique_ptr<omf::OMFObjectFile> OMF;

  /// Merged section data: one contiguous buffer per SEGDEF, built from LEDATA.
  /// Index matches segdefs (1-based in OMF, but we store 0-based here).
  struct SectionData {
    std::vector<uint8_t> Data;
    uint32_t Size; // = segdef.length (may exceed Data if BSS)
  };
  std::vector<SectionData> SectionsData; // indexed 0..numSegdefs-1

  /// Per-section list of fixup indices into OMF->getFixups().
  std::vector<std::vector<size_t>> SectionFixups; // indexed 0..numSegdefs-1

  /// Total symbol count (pubdefs + extdefs).
  size_t NumSymbols = 0;

  /// Whether any segment uses 32-bit addressing.
  bool Has32BitSegments = false;
};

} // namespace object
} // namespace llvm

#endif // LLVM_OBJECT_OMFOBJECTFILEADAPTER_H
