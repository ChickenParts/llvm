//===- Go32.cpp -----------------------------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "COFFLinkerContext.h"
#include "InputFiles.h"
#include "LLDMapFile.h"
#include "MapFile.h"
#include "Symbols.h"
#include "Writer.h"
#include "lld/Common/ErrorHandler.h"
#include "llvm/ADT/STLExtras.h"
#include "llvm/BinaryFormat/COFF.h"
#include "llvm/MC/StringTableBuilder.h"
#include "llvm/Object/COFF.h"
#include "llvm/Support/Alignment.h"
#include "llvm/Support/Endian.h"
#include "llvm/Support/FileOutputBuffer.h"
#include "llvm/Support/MathExtras.h"
#include "llvm/Support/MemoryBuffer.h"
#include <algorithm>
#include <cstring>
#include <limits>
#include <memory>
#include <string>
#include <vector>

using namespace llvm;
using namespace llvm::COFF;
using namespace llvm::object;
using namespace llvm::support::endian;
using namespace lld;

namespace lld::coff {
namespace {
constexpr uint32_t go32Alignment = 0x200;
constexpr uint32_t go32ImageBase = 0x1000;

enum class Go32SectionKind { Text, Data, Bss, Debug, Ignore, Unsupported };

Go32SectionKind classifySection(StringRef name) {
  // Accept the generic COFF names emitted by earlier LLVM GO32 builds.
  if (name == ".text" || name.starts_with(".text.") ||
      name.starts_with(".text$") ||
      name.starts_with(".gnu.linkonce.t") ||
      name.starts_with(".gnu.linkonce.r") || name.starts_with(".const") ||
      name.starts_with(".ro") || name == ".rdata" ||
      name.starts_with(".rdata.") || name.starts_with(".rdata$"))
    return Go32SectionKind::Text;
  if (name == ".bss" || name.starts_with(".gnu.linkonce.b"))
    return Go32SectionKind::Bss;
  if (name.starts_with(".ctors") || name == ".ctor" ||
      name.starts_with(".dtors") || name == ".dtor" || name == ".data" ||
      name.starts_with(".data.") || name.starts_with(".bss.") ||
      name.starts_with(".gcc_exc") || name.starts_with(".eh_fram") ||
      name.starts_with(".gnu.linkonce.d"))
    return Go32SectionKind::Data;
  if (name.starts_with(".debug") || name.starts_with(".stab") ||
      name.starts_with(".gnu.linkonce.wi.") || name == ".line" ||
      name == ".comment")
    return Go32SectionKind::Debug;
  if (name == ".llvm_addrsig" || name.starts_with(".llvm.") ||
      name.starts_with(".note.") || name == ".drectve" ||
      name.starts_with(".gnu.lto_"))
    return Go32SectionKind::Ignore;
  return Go32SectionKind::Unsupported;
}

class Go32Writer {
public:
  explicit Go32Writer(COFFLinkerContext &ctx) : ctx(ctx) {}

  void run() {
    if (ctx.config.machine != I386) {
      Err(ctx) << "GO32 output requires i386 COFF inputs";
      return;
    }
    if (!collectChunks() || !createOutputSections() || !layout())
      return;
    writeLLDMapFile(ctx);
    writeMapFile(ctx);
    writeFile();
  }

private:
  bool collectChunks();
  bool createOutputSections();
  bool layout();
  bool placeChunks(ArrayRef<Chunk *> chunks, OutputSection &section,
                   uint64_t base, uint64_t &end, uint64_t alignment = 0);
  void setScriptSymbol(StringRef name, uint64_t value);
  void writeFile();

  COFFLinkerContext &ctx;
  std::vector<Chunk *> textChunks;
  std::vector<Chunk *> ctorChunks;
  std::vector<Chunk *> dtorChunks;
  std::vector<Chunk *> dataChunks;
  std::vector<Chunk *> bssInDataChunks;
  std::vector<Chunk *> gccExceptionChunks;
  std::vector<Chunk *> ehFrameChunks;
  std::vector<Chunk *> linkOnceDataChunks;
  std::vector<Chunk *> bssChunks;
  std::vector<std::pair<StringRef, std::vector<Chunk *>>> debugChunks;
  std::vector<std::unique_ptr<OutputSection>> ownedSections;
  StringTableBuilder strtab{StringTableBuilder::WinCOFF};
  OutputSection *textSection = nullptr;
  OutputSection *dataSection = nullptr;
  OutputSection *bssSection = nullptr;
  uint64_t coffOffset = 0;
  uint64_t textAddress = 0;
  uint64_t textFileSize = 0;
  uint64_t dataAddress = 0;
  uint64_t dataFileSize = 0;
  uint64_t bssAddress = 0;
  uint64_t bssSize = 0;
  uint64_t debugFileEnd = 0;
};

bool Go32Writer::collectChunks() {
  for (Chunk *chunk : ctx.driver.getChunks()) {
    auto *section = dyn_cast<SectionChunk>(chunk);
    if (section && !section->live)
      continue;
    if (auto *common = dyn_cast<CommonChunk>(chunk)) {
      if (!common->live)
        continue;
      bssChunks.push_back(chunk);
      continue;
    }

    StringRef name = chunk->getSectionName();
    switch (classifySection(name)) {
    case Go32SectionKind::Text:
      textChunks.push_back(chunk);
      break;
    case Go32SectionKind::Bss:
      bssChunks.push_back(chunk);
      break;
    case Go32SectionKind::Data:
      if (name.starts_with(".ctors") || name == ".ctor")
        ctorChunks.push_back(chunk);
      else if (name.starts_with(".dtors") || name == ".dtor")
        dtorChunks.push_back(chunk);
      else if (name.starts_with(".bss."))
        bssInDataChunks.push_back(chunk);
      else if (name.starts_with(".gcc_exc"))
        gccExceptionChunks.push_back(chunk);
      else if (name.starts_with(".eh_fram"))
        ehFrameChunks.push_back(chunk);
      else if (name.starts_with(".gnu.linkonce.d"))
        linkOnceDataChunks.push_back(chunk);
      else
        dataChunks.push_back(chunk);
      break;
    case Go32SectionKind::Debug: {
      // DJGPP.DJL merges GNU linkonce type units into .debug_info.
      StringRef outputName = name.starts_with(".gnu.linkonce.wi.")
                                 ? ".debug_info"
                                 : name;
      auto it = llvm::find_if(
          debugChunks,
          [&](const auto &entry) { return entry.first == outputName; });
      if (it == debugChunks.end())
        debugChunks.emplace_back(outputName, std::vector<Chunk *>{chunk});
      else
        it->second.push_back(chunk);
      break;
    }
    case Go32SectionKind::Ignore:
      break;
    case Go32SectionKind::Unsupported:
      Err(ctx) << "unsupported GO32 input section '" << name << "'";
      return false;
    }
  }

  auto sortByName = [](std::vector<Chunk *> &chunks) {
    llvm::stable_sort(chunks, [](Chunk *a, Chunk *b) {
      auto rank = [](StringRef name) {
        if (name == ".ctor" || name == ".dtor")
          return 1;
        if (name == ".ctors" || name == ".dtors")
          return 2;
        return 0;
      };
      StringRef aName = a->getSectionName(), bName = b->getSectionName();
      if (rank(aName) != rank(bName))
        return rank(aName) < rank(bName);
      return aName < bName;
    });
  };
  sortByName(ctorChunks);
  sortByName(dtorChunks);
  return true;
}

bool Go32Writer::createOutputSections() {
  if (debugChunks.size() > UINT16_MAX - 3) {
    Err(ctx) << "too many GO32 output sections";
    return false;
  }
  ctx.outputSections.clear();
  auto create = [&](StringRef name, uint32_t characteristics) {
    auto section = std::make_unique<OutputSection>(name, characteristics);
    section->sectionIndex = ctx.outputSections.size() + 1;
    ctx.outputSections.push_back(section.get());
    OutputSection *result = section.get();
    ownedSections.push_back(std::move(section));
    return result;
  };

  textSection = create(".text", IMAGE_SCN_CNT_CODE);
  dataSection = create(".data", IMAGE_SCN_CNT_INITIALIZED_DATA);
  bssSection = create(".bss", IMAGE_SCN_CNT_UNINITIALIZED_DATA);

  for (Chunk *chunk : textChunks) {
    textSection->addChunk(chunk);
    chunk->setOutputSectionIdx(textSection->sectionIndex);
  }
  auto addDataChunks = [&](ArrayRef<Chunk *> chunks) {
    for (Chunk *chunk : chunks) {
      dataSection->addChunk(chunk);
      chunk->setOutputSectionIdx(dataSection->sectionIndex);
    }
  };
  addDataChunks(ctorChunks);
  addDataChunks(dtorChunks);
  addDataChunks(dataChunks);
  addDataChunks(bssInDataChunks);
  addDataChunks(gccExceptionChunks);
  addDataChunks(ehFrameChunks);
  addDataChunks(linkOnceDataChunks);
  for (Chunk *chunk : bssChunks) {
    bssSection->addChunk(chunk);
    chunk->setOutputSectionIdx(bssSection->sectionIndex);
  }

  // The DJGPP script lays debugging sections at VMA zero after .bss.
  for (auto &entry : debugChunks) {
    OutputSection *debug = create(entry.first, IMAGE_SCN_LNK_INFO);
    for (Chunk *chunk : entry.second) {
      debug->addChunk(chunk);
      chunk->setOutputSectionIdx(debug->sectionIndex);
    }
  }

  // GO32's COFF section headers use the string table for names longer than
  // eight bytes. The table follows the file-resident debug sections.
  std::vector<OutputSection *> longNameSections;
  for (OutputSection *section : ctx.outputSections) {
    if (section->name.size() <= COFF::NameSize)
      continue;
    strtab.add(section->name, /*Priority=*/UINT8_MAX);
    longNameSections.push_back(section);
  }
  if (!longNameSections.empty()) {
    strtab.finalize();
    for (OutputSection *section : longNameSections)
      section->setStringTableOff(strtab.getOffset(section->name));
  }
  return true;
}

bool Go32Writer::placeChunks(ArrayRef<Chunk *> chunks, OutputSection &section,
                             uint64_t base, uint64_t &end, uint64_t alignment) {
  uint64_t offset = end - base;
  if (end > UINT32_MAX) {
    Err(ctx) << "GO32 output section is larger than 4 GB: " << section.name;
    return false;
  }
  for (Chunk *chunk : chunks) {
    offset = alignTo(offset, alignment ? alignment : chunk->getAlignment());
    if (base + offset > UINT32_MAX ||
        chunk->getSize() > UINT32_MAX - (base + offset)) {
      Err(ctx) << "GO32 output section is larger than 4 GB: " << section.name;
      return false;
    }
    chunk->setRVA(base + offset);
    offset += chunk->getSize();
  }
  end = base + offset;
  return true;
}

void Go32Writer::setScriptSymbol(StringRef name, uint64_t value) {
  if (auto *symbol = dyn_cast_or_null<DefinedAbsolute>(ctx.symtab.find(name)))
    symbol->setVA(value);
}

bool Go32Writer::layout() {
  if (ctx.config.dosStub) {
    StringRef stub = ctx.config.dosStub->getBuffer();
    if (stub.size() < 8 || stub[0] != 'M' || stub[1] != 'Z') {
      Err(ctx) << "GO32 stub is not an MZ executable";
      return false;
    }
    uint16_t bytesInLastPage = read16le(stub.data() + 2);
    uint16_t pageCount = read16le(stub.data() + 4);
    if (pageCount == 0 || bytesInLastPage > 511) {
      Err(ctx) << "GO32 stub has an invalid MZ length";
      return false;
    }
    uint64_t declaredSize =
        bytesInLastPage ? uint64_t(pageCount - 1) * 512 + bytesInLastPage
                        : uint64_t(pageCount) * 512;
    if (declaredSize != stub.size() || stub.size() % 8) {
      Err(ctx) << "GO32 stub length does not match its MZ header or is not "
                  "8-byte aligned";
      return false;
    }
    coffOffset = stub.size();
  }

  const uint64_t headerSize = sizeof(coff_file_header) + 28 +
                              sizeof(coff_section) * ctx.outputSections.size();
  textAddress = coffOffset + go32ImageBase + headerSize;
  uint64_t textEnd = textAddress;
  if (!placeChunks(textChunks, *textSection, textAddress, textEnd))
    return false;

  uint64_t cursor = textEnd;
  setScriptSymbol("etext", cursor);
  setScriptSymbol("_etext", cursor);
  dataAddress = alignTo(cursor, go32Alignment);
  if (dataAddress > UINT32_MAX) {
    Err(ctx) << "GO32 output section is larger than 4 GB: .text";
    return false;
  }
  textFileSize = dataAddress - textAddress;

  uint64_t dataEnd = dataAddress;
  auto place = [&](ArrayRef<Chunk *> chunks, uint64_t alignment = 0) {
    return placeChunks(chunks, *dataSection, dataAddress, dataEnd, alignment);
  };
  auto reserveData = [&](uint64_t size) {
    if (dataEnd > UINT32_MAX || size > UINT32_MAX - dataEnd) {
      Err(ctx) << "GO32 output section is larger than 4 GB: .data";
      return false;
    }
    dataEnd += size;
    return true;
  };
  setScriptSymbol("djgpp_first_ctor", dataEnd);
  // The CRT walks these ranges as arrays of 32-bit function pointers. Legacy
  // COFF sections default to 16-byte alignment, so preserve pointer alignment
  // without emitting padding that would be mistaken for a null callback.
  if (!place(ctorChunks, sizeof(uint32_t)))
    return false;
  setScriptSymbol("djgpp_last_ctor", dataEnd);
  setScriptSymbol("djgpp_first_dtor", dataEnd);
  if (!place(dtorChunks, sizeof(uint32_t)))
    return false;
  setScriptSymbol("djgpp_last_dtor", dataEnd);
  setScriptSymbol("__environ", dataEnd);
  setScriptSymbol("_environ", dataEnd);
  if (!reserveData(sizeof(uint32_t)) || !place(dataChunks) ||
      !place(bssInDataChunks) || !place(gccExceptionChunks))
    return false;
  uint64_t alignedDataEnd = dataAddress + alignTo(dataEnd - dataAddress, 4);
  if (!reserveData(alignedDataEnd - dataEnd))
    return false;
  setScriptSymbol("___EH_FRAME_BEGIN__", dataEnd);
  // GO32 registers .eh_frame as one contiguous stream. libgcc treats a zero
  // initial length as the end of that stream, so padding from an input
  // section's larger COFF alignment would hide every following frame record.
  // Match the i386go32 script's word-aligned concatenation.
  if (!place(ehFrameChunks, 4))
    return false;
  setScriptSymbol("___EH_FRAME_END__", dataEnd);
  if (!reserveData(sizeof(uint32_t)) || !place(linkOnceDataChunks))
    return false;
  setScriptSymbol("edata", dataEnd);
  setScriptSymbol("_edata", dataEnd);
  bssAddress =
      std::max(dataAddress + go32Alignment, alignTo(dataEnd, go32Alignment));
  if (bssAddress > UINT32_MAX) {
    Err(ctx) << "GO32 output section is larger than 4 GB: .data";
    return false;
  }
  dataFileSize = bssAddress - dataAddress;

  uint64_t bssEnd = bssAddress;
  if (!placeChunks(bssChunks, *bssSection, bssAddress, bssEnd))
    return false;
  setScriptSymbol("end", bssEnd);
  setScriptSymbol("_end", bssEnd);
  bssSize = alignTo(bssEnd - bssAddress, go32Alignment);
  if (bssSize > UINT32_MAX - bssAddress) {
    Err(ctx) << "GO32 output section is larger than 4 GB: .bss";
    return false;
  }

  for (OutputSection *debug : ArrayRef(ctx.outputSections).drop_front(3)) {
    uint64_t debugEnd = 0;
    if (!placeChunks(debug->chunks, *debug, 0, debugEnd))
      return false;
    debug->header.VirtualAddress = 0;
    debug->header.VirtualSize = 0;
    if (bssAddress + debugFileEnd + debugEnd > UINT32_MAX) {
      Err(ctx) << "GO32 output file is larger than 4 GB";
      return false;
    }
    debug->header.PointerToRawData = bssAddress - coffOffset + debugFileEnd;
    debug->header.SizeOfRawData = debugEnd;
    debugFileEnd += debugEnd;
  }

  auto setSection = [&](OutputSection *section, uint64_t address,
                        uint64_t virtualSize, uint64_t rawSize,
                        uint64_t rawOffset) {
    section->header.VirtualAddress = address;
    section->header.VirtualSize = virtualSize;
    section->header.SizeOfRawData = rawSize;
    section->header.PointerToRawData = rawOffset;
  };
  setSection(textSection, textAddress, textAddress, textFileSize,
             textAddress - coffOffset);
  setSection(dataSection, dataAddress, dataAddress, dataFileSize,
             dataAddress - coffOffset);
  setSection(bssSection, bssAddress, bssAddress, bssSize, 0);
  return true;
}

void Go32Writer::writeFile() {
  uint64_t fileSize = bssAddress + debugFileEnd;
  if (coffOffset > fileSize || fileSize > UINT32_MAX ||
      fileSize > std::numeric_limits<size_t>::max()) {
    Err(ctx) << "GO32 output is too large";
    return;
  }
  uint64_t stringTableOffset = 0;
  if (!strtab.empty()) {
    stringTableOffset = fileSize - coffOffset;
    if (strtab.getSize() > UINT32_MAX - fileSize ||
        strtab.getSize() > std::numeric_limits<size_t>::max() - fileSize) {
      Err(ctx) << "GO32 output is too large";
      return;
    }
    fileSize += strtab.getSize();
  }
  auto bufferOrErr = FileOutputBuffer::create(ctx.config.outputFile, fileSize,
                                              FileOutputBuffer::F_executable);
  if (!bufferOrErr) {
    Err(ctx) << "failed to open " << ctx.config.outputFile << ": "
             << toString(bufferOrErr.takeError());
    return;
  }
  std::unique_ptr<FileOutputBuffer> buffer = std::move(*bufferOrErr);
  uint8_t *buf = buffer->getBufferStart();
  memset(buf, 0, fileSize);

  if (ctx.config.dosStub)
    memcpy(buf, ctx.config.dosStub->getBufferStart(),
           ctx.config.dosStub->getBufferSize());

  auto *coff = reinterpret_cast<coff_file_header *>(buf + coffOffset);
  coff->Machine = I386;
  coff->NumberOfSections = ctx.outputSections.size();
  coff->TimeDateStamp = ctx.config.timestamp;
  coff->SizeOfOptionalHeader = 28;
  coff->PointerToSymbolTable = stringTableOffset;
  coff->Characteristics =
      IMAGE_FILE_EXECUTABLE_IMAGE | IMAGE_FILE_32BIT_MACHINE |
      IMAGE_FILE_LINE_NUMS_STRIPPED | IMAGE_FILE_RELOCS_STRIPPED;

  uint8_t *optionalHeader = buf + coffOffset + sizeof(coff_file_header);
  write16le(optionalHeader, PE32Header::PE32);
  optionalHeader[2] = 14;
  write32le(optionalHeader + 4, textFileSize);
  write32le(optionalHeader + 8, dataFileSize);
  write32le(optionalHeader + 12, bssSize);
  if (!ctx.config.noEntry) {
    auto *entry = dyn_cast_or_null<Defined>(ctx.symtab.entry);
    if (!entry) {
      Err(ctx) << "GO32 entry point is not defined";
      return;
    }
    write32le(optionalHeader + 16, entry->getRVA());
  }
  write32le(optionalHeader + 20, textAddress);
  write32le(optionalHeader + 24, dataAddress);

  uint8_t *sectionHeaders = optionalHeader + 28;
  for (OutputSection *section : ctx.outputSections) {
    section->writeHeaderTo(sectionHeaders, false);
    sectionHeaders += sizeof(coff_section);
  }

  memset(buf + textAddress, 0x90, textFileSize);
  for (Chunk *chunk : textChunks)
    chunk->writeTo(buf + chunk->getRVA());
  for (Chunk *chunk : dataSection->chunks)
    if (chunk->hasData)
      chunk->writeTo(buf + chunk->getRVA());
  for (OutputSection *section : ArrayRef(ctx.outputSections).drop_front(3))
    for (Chunk *chunk : section->chunks)
      chunk->writeTo(buf + coffOffset + section->getFileOff() +
                     chunk->getRVA() - section->getRVA());

  if (!strtab.empty())
    strtab.write(buf + coffOffset + stringTableOffset);

  if (Error error = buffer->commit())
    Err(ctx) << "failed to write " << ctx.config.outputFile << ": "
             << toString(std::move(error));
}
} // namespace

void writeGo32Result(COFFLinkerContext &ctx) { Go32Writer(ctx).run(); }
} // namespace lld::coff
