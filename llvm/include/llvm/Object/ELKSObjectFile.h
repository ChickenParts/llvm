//===- ELKSObjectFile.h - ELKS a.out object file reader ---------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Declares the ELKSObjectFile class for reading ELKS a.out executables.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_OBJECT_ELKSOBJECTFILE_H
#define LLVM_OBJECT_ELKSOBJECTFILE_H

#include "llvm/Object/ObjectFile.h"
#include "llvm/Support/Compiler.h"
#include "llvm/TargetParser/SubtargetFeature.h"

namespace llvm {
namespace object {

/// Reader for ELKS a.out executables (Embeddable Linux Kernel Subset).
///
/// The ELKS a.out format has a 32-byte header followed by text and data
/// segments. The header magic is 0x0301.
///
/// Sections exposed:
///   index 0: .text (code)
///   index 1: .data (initialized data)
///   index 2: .bss  (uninitialized data, virtual)
class LLVM_ABI ELKSObjectFile : public ObjectFile {
public:
  ELKSObjectFile(MemoryBufferRef Object, Error &Err);

  static bool classof(const Binary *V) { return V->isELKS(); }

  // ObjectFile interface.
  section_iterator section_begin() const override;
  section_iterator section_end() const override;

  uint8_t getBytesInAddress() const override { return 2; }
  StringRef getFileFormatName() const override { return "ELKS-aout"; }
  Triple::ArchType getArch() const override { return Triple::x86; }
  Triple::OSType getOS() const override { return Triple::Linux; }
  Expected<SubtargetFeatures> getFeatures() const override {
    return SubtargetFeatures();
  }
  bool isRelocatableObject() const override { return false; }
  bool is64Bit() const override { return false; }

  Expected<uint64_t> getStartAddress() const override;

  // Symbol iterators (ELKS a.out has no symbol table in MVP).
  void moveSymbolNext(DataRefImpl &Symb) const override;
  basic_symbol_iterator symbol_begin() const override;
  basic_symbol_iterator symbol_end() const override;

  /// Return true if the buffer looks like an ELKS a.out file.
  static bool isELKSFile(MemoryBufferRef Buf);

  uint16_t getTextSize() const { return TextSize; }
  uint16_t getDataSize() const { return DataSize; }
  uint16_t getBSSSize() const { return BSSSize; }
  uint16_t getEntryPoint() const { return EntryPoint; }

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
  uint16_t TextSize = 0;
  uint16_t DataSize = 0;
  uint16_t BSSSize = 0;
  uint16_t EntryPoint = 0;

  // Number of sections present (2 if data > 0, else 1; +1 if bss > 0).
  unsigned NumSections = 0;

  static constexpr uint32_t HeaderSize = 32;
};

} // namespace object
} // namespace llvm

#endif // LLVM_OBJECT_ELKSOBJECTFILE_H
