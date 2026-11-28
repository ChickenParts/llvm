//===- LEWriter.cpp -------------------------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "LEWriter.h"
#include "llvm/ADT/StringRef.h"
#include "llvm/Support/Error.h"
#include <algorithm>
#include <iterator>
#include <limits>
#include <map>
#include <set>
#include <utility>

using namespace llvm;

namespace lld::coff::le {
namespace {
constexpr uint32_t PageSize = 4096;
constexpr size_t DosStubSize = 128;
constexpr size_t HeaderSize = 196;
constexpr size_t HeaderOffset = DosStubSize;
constexpr size_t ResourceOffsetField = 0xB8;
constexpr size_t ResourceLengthField = 0xBC;
constexpr size_t DeviceIdField = 0xC0;
constexpr size_t DDKVersionField = 0xC2;

constexpr uint32_t ObjectHasPreload = 0x0040;
constexpr uint32_t ModuleFlagsStatic = 0x00028000;
constexpr uint32_t ModuleFlagsDynamic = 0x00038000;

constexpr uint8_t SourceOffset32 = 0x07;
constexpr uint8_t SourceOffset32Relative = 0x08;
constexpr uint8_t TargetInternal = 0x00;
constexpr uint8_t TargetImportOrdinal = 0x01;
constexpr uint8_t TargetImportName = 0x02;
constexpr uint8_t TargetAdditive = 0x04;
constexpr uint8_t TargetOffset32 = 0x10;
constexpr uint8_t TargetAdditive32 = 0x20;
constexpr uint8_t TargetObjectModule16 = 0x40;
constexpr uint8_t TargetOrdinal8 = 0x80;

constexpr uint8_t PageValid = 0;
constexpr uint8_t EntryBundleEmpty = 0;
constexpr uint8_t EntryBundle32 = 3;
constexpr uint8_t EntryExported = 0x01;
constexpr uint8_t EntrySharedData = 0x02;

Error writerError(const Twine &message) {
  return createStringError(std::errc::invalid_argument, "LE writer: %s",
                           message.str().c_str());
}

Error validateName(StringRef name, StringRef what, bool allowEmpty = false) {
  if (!allowEmpty && name.empty())
    return writerError(what + " must not be empty");
  if (name.size() > std::numeric_limits<uint8_t>::max())
    return writerError(what + " is longer than 255 bytes");
  if (name.find('\0') != StringRef::npos)
    return writerError(what + " contains a NUL byte");
  return Error::success();
}

void append8(std::vector<uint8_t> &data, uint8_t value) {
  data.push_back(value);
}

void append16(std::vector<uint8_t> &data, uint16_t value) {
  data.push_back(static_cast<uint8_t>(value));
  data.push_back(static_cast<uint8_t>(value >> 8));
}

void append32(std::vector<uint8_t> &data, uint32_t value) {
  data.push_back(static_cast<uint8_t>(value));
  data.push_back(static_cast<uint8_t>(value >> 8));
  data.push_back(static_cast<uint8_t>(value >> 16));
  data.push_back(static_cast<uint8_t>(value >> 24));
}

void patch16(std::vector<uint8_t> &data, size_t offset, uint16_t value) {
  data[offset] = static_cast<uint8_t>(value);
  data[offset + 1] = static_cast<uint8_t>(value >> 8);
}

void patch32(std::vector<uint8_t> &data, size_t offset, uint32_t value) {
  data[offset] = static_cast<uint8_t>(value);
  data[offset + 1] = static_cast<uint8_t>(value >> 8);
  data[offset + 2] = static_cast<uint8_t>(value >> 16);
  data[offset + 3] = static_cast<uint8_t>(value >> 24);
}

void appendName(std::vector<uint8_t> &data, StringRef name) {
  append8(data, static_cast<uint8_t>(name.size()));
  data.insert(data.end(), name.bytes_begin(), name.bytes_end());
}

void appendNamedOrdinal(std::vector<uint8_t> &data, StringRef name,
                        uint16_t ordinal) {
  appendName(data, name);
  append16(data, ordinal);
}

uint64_t pageCount(size_t size) {
  return size / PageSize + (size % PageSize != 0);
}

struct ObjectLayout {
  uint32_t mapIndex = 0;
  uint32_t mapSize = 0;
};

struct EncodedFixup {
  int32_t sourceOffset = 0;
  std::vector<uint8_t> bytes;
};

Expected<uint32_t> relativeHeaderOffset(size_t fileOffset) {
  if (fileOffset < HeaderOffset || fileOffset - HeaderOffset > UINT32_MAX)
    return writerError("loader table offset exceeds the LE header range");
  return static_cast<uint32_t>(fileOffset - HeaderOffset);
}

Expected<std::vector<uint8_t>>
encodeFixupRecord(const Fixup &fixup, int32_t sourceOffset,
                  const std::map<std::string, uint16_t> &moduleOrdinals,
                  const std::map<std::string, uint32_t> &procedureOffsets) {
  std::vector<uint8_t> record;
  uint8_t targetFlags = TargetInternal;
  uint32_t targetOffset = 0;
  uint32_t importModuleOrdinal = 0;
  uint32_t importOrdinal = 0;
  bool importByName = false;

  if (fixup.import) {
    auto module = moduleOrdinals.find(fixup.import->module);
    if (module == moduleOrdinals.end())
      return writerError("fixup references an unindexed import module");
    importModuleOrdinal = module->second;

    if (const auto *name = std::get_if<std::string>(&fixup.import->entry)) {
      auto procedure = procedureOffsets.find(*name);
      if (procedure == procedureOffsets.end())
        return writerError("fixup references an unindexed import name");
      importByName = true;
      targetOffset = procedure->second;
      targetFlags |= TargetImportName;
      if (targetOffset > UINT16_MAX)
        targetFlags |= TargetOffset32;
    } else {
      importOrdinal = std::get<uint32_t>(fixup.import->entry);
      targetFlags |= TargetImportOrdinal;
      if (importOrdinal <= UINT8_MAX)
        targetFlags |= TargetOrdinal8;
    }

    if (importModuleOrdinal > UINT8_MAX)
      targetFlags |= TargetObjectModule16;
  } else {
    targetOffset = fixup.targetOffset;
    if (fixup.targetObject > UINT8_MAX)
      targetFlags |= TargetObjectModule16;
    if (targetOffset > UINT16_MAX)
      targetFlags |= TargetOffset32;
  }

  if (fixup.addend != 0) {
    targetFlags |= TargetAdditive;
    if (fixup.addend < 0 || fixup.addend > UINT16_MAX)
      targetFlags |= TargetAdditive32;
  }

  append8(record, fixup.relative ? SourceOffset32Relative : SourceOffset32);
  append8(record, targetFlags);
  append16(record, static_cast<uint16_t>(sourceOffset));

  if (fixup.import) {
    if (targetFlags & TargetObjectModule16)
      append16(record, static_cast<uint16_t>(importModuleOrdinal));
    else
      append8(record, static_cast<uint8_t>(importModuleOrdinal));

    if (importByName) {
      if (targetFlags & TargetOffset32)
        append32(record, targetOffset);
      else
        append16(record, static_cast<uint16_t>(targetOffset));
    } else if (targetFlags & TargetOrdinal8) {
      append8(record, static_cast<uint8_t>(importOrdinal));
    } else {
      append16(record, static_cast<uint16_t>(importOrdinal));
    }
  } else {
    if (targetFlags & TargetObjectModule16)
      append16(record, fixup.targetObject);
    else
      append8(record, static_cast<uint8_t>(fixup.targetObject));

    if (targetFlags & TargetOffset32)
      append32(record, targetOffset);
    else
      append16(record, static_cast<uint16_t>(targetOffset));
  }

  if (targetFlags & TargetAdditive) {
    if (targetFlags & TargetAdditive32)
      append32(record, static_cast<uint32_t>(fixup.addend));
    else
      append16(record, static_cast<uint16_t>(fixup.addend));
  }

  return record;
}

Error appendEntryTable(std::vector<uint8_t> &file, std::vector<Entry> entries) {
  std::sort(entries.begin(), entries.end(),
            [](const Entry &left, const Entry &right) {
              return left.ordinal < right.ordinal;
            });

  uint16_t previousOrdinal = 0;
  size_t nextEntry = 0;
  while (nextEntry < entries.size()) {
    const Entry &first = entries[nextEntry];
    if (first.ordinal <= previousOrdinal)
      return writerError("entry ordinals must be unique and nonzero");

    uint32_t gap = static_cast<uint32_t>(first.ordinal) - previousOrdinal - 1;
    while (gap != 0) {
      uint8_t count = static_cast<uint8_t>(std::min<uint32_t>(gap, 255));
      append8(file, count);
      append8(file, EntryBundleEmpty);
      gap -= count;
    }

    size_t runEnd = nextEntry + 1;
    while (runEnd < entries.size() && runEnd - nextEntry < 255 &&
           entries[runEnd].object == first.object &&
           entries[runEnd].ordinal ==
               static_cast<uint16_t>(entries[runEnd - 1].ordinal + 1))
      ++runEnd;

    append8(file, static_cast<uint8_t>(runEnd - nextEntry));
    append8(file, EntryBundle32);
    append16(file, first.object);
    for (size_t i = nextEntry; i < runEnd; ++i) {
      uint8_t flags = EntryExported;
      // VxD ordinal 1 is the DDB, a shared data entry (0x03 in retail VIP).
      if (entries[i].ordinal == 1)
        flags |= EntrySharedData;
      append8(file, flags);
      append32(file, entries[i].offset);
    }

    previousOrdinal = entries[runEnd - 1].ordinal;
    nextEntry = runEnd;
  }

  append8(file, 0); // A zero bundle count terminates the entry table.
  return Error::success();
}
} // namespace

Expected<std::vector<uint8_t>> write(const Image &image) {
  if (Error error = validateName(image.moduleName, "module name"))
    return std::move(error);
  if (Error error = validateName(image.description, "description", true))
    return std::move(error);
  if (image.objects.empty())
    return writerError("image has no objects");
  if (image.objects.size() > UINT16_MAX)
    return writerError("image has more than 65535 objects");

  std::vector<ObjectLayout> objectLayouts;
  objectLayouts.reserve(image.objects.size());
  uint64_t totalPages = 0;
  uint64_t preloadPages = 0;
  for (size_t i = 0; i < image.objects.size(); ++i) {
    const Object &object = image.objects[i];
    if (object.virtualSize == 0)
      return writerError(Twine("object ") + Twine(i + 1) +
                         " has zero virtual size");
    if (object.contents.size() > object.virtualSize)
      return writerError(Twine("object ") + Twine(i + 1) +
                         " initialized contents exceed its virtual size");
    if (static_cast<uint64_t>(object.base) + object.virtualSize >
        (uint64_t(1) << 32))
      return writerError(Twine("object ") + Twine(i + 1) +
                         " virtual address range overflows 32 bits");

    uint64_t pages = pageCount(object.contents.size());
    if (totalPages + pages > 0xFFFFFF)
      return writerError("image has more than 24-bit LE pages");
    objectLayouts.push_back(
        {static_cast<uint32_t>(totalPages + 1), static_cast<uint32_t>(pages)});
    totalPages += pages;
    if (object.flags & ObjectHasPreload)
      preloadPages += pages;
  }

  std::vector<Entry> entries = image.entries;
  std::sort(entries.begin(), entries.end(),
            [](const Entry &left, const Entry &right) {
              return left.ordinal < right.ordinal;
            });
  std::set<uint16_t> ordinals;
  std::set<std::string> exportNames;
  for (const Entry &entry : entries) {
    if (entry.ordinal == 0)
      return writerError("entry ordinals must be nonzero");
    if (entry.object == 0 || entry.object > image.objects.size())
      return writerError(Twine("entry ") + Twine(entry.ordinal) +
                         " names an invalid object");
    if (entry.offset >= image.objects[entry.object - 1].virtualSize)
      return writerError(Twine("entry ") + Twine(entry.ordinal) +
                         " offset is outside its object");
    if (!ordinals.insert(entry.ordinal).second)
      return writerError("entry ordinals must be unique and nonzero");
    if (!entry.name.empty()) {
      if (Error error = validateName(entry.name, "export name"))
        return std::move(error);
      if (!exportNames.insert(entry.name).second)
        return writerError("export names must be unique");
    }
  }

  std::set<std::string> importModules;
  std::set<std::string> importNames;
  std::vector<std::vector<EncodedFixup>> pageFixups(totalPages);
  std::vector<std::vector<std::pair<uint64_t, uint64_t>>> sourceRanges(
      image.objects.size());

  for (const Fixup &fixup : image.fixups) {
    if (fixup.object == 0 || fixup.object > image.objects.size())
      return writerError("fixup source object is out of range");
    const Object &source = image.objects[fixup.object - 1];
    uint64_t endOffset = static_cast<uint64_t>(fixup.offset) + 4;
    if (endOffset > source.virtualSize || endOffset > source.contents.size())
      return writerError(
          "32-bit fixup source is outside initialized object data");

    if (fixup.import) {
      if (Error error = validateName(fixup.import->module, "import module"))
        return std::move(error);
      importModules.insert(fixup.import->module);
      if (const auto *name = std::get_if<std::string>(&fixup.import->entry)) {
        if (Error error = validateName(*name, "import procedure name"))
          return std::move(error);
        importNames.insert(*name);
      } else {
        uint32_t ordinal = std::get<uint32_t>(fixup.import->entry);
        if (ordinal == 0 || ordinal > UINT16_MAX)
          return writerError("import ordinal must be between 1 and 65535");
      }
    } else {
      if (fixup.targetObject == 0 || fixup.targetObject > image.objects.size())
        return writerError("fixup target object is out of range");
      if (fixup.targetOffset >
          image.objects[fixup.targetObject - 1].virtualSize)
        return writerError("fixup target offset is outside its object");
    }

    sourceRanges[fixup.object - 1].emplace_back(fixup.offset, endOffset);
  }

  if (importModules.size() > UINT16_MAX)
    return writerError("image has more than 65535 imported modules");

  for (auto &ranges : sourceRanges) {
    std::sort(ranges.begin(), ranges.end());
    for (size_t i = 1; i < ranges.size(); ++i)
      if (ranges[i].first < ranges[i - 1].second)
        return writerError("fixup source ranges overlap");
  }

  std::map<std::string, uint16_t> moduleOrdinals;
  uint16_t nextModuleOrdinal = 1;
  for (const std::string &module : importModules)
    moduleOrdinals.emplace(module, nextModuleOrdinal++);

  std::map<std::string, uint32_t> procedureOffsets;
  uint64_t nextProcedureOffset = 1; // Offset zero is the required null entry.
  for (const std::string &name : importNames) {
    if (nextProcedureOffset > UINT32_MAX)
      return writerError("import procedure name table exceeds 32 bits");
    procedureOffsets.emplace(name, static_cast<uint32_t>(nextProcedureOffset));
    nextProcedureOffset += 1 + name.size();
  }

  for (const Fixup &fixup : image.fixups) {
    const ObjectLayout &sourceLayout = objectLayouts[fixup.object - 1];
    uint32_t firstPage = fixup.offset / PageSize;
    uint32_t lastPage =
        static_cast<uint32_t>((uint64_t(fixup.offset) + 3) / PageSize);
    for (uint32_t page = firstPage; page <= lastPage; ++page) {
      int64_t pageOffset = static_cast<int64_t>(fixup.offset) -
                           static_cast<int64_t>(page) * PageSize;
      if (pageOffset < INT16_MIN || pageOffset > INT16_MAX)
        return writerError(
            "cross-page fixup source offset does not fit 16 bits");
      uint64_t logicalPage = sourceLayout.mapIndex - 1 + page;
      if (logicalPage >= totalPages)
        return writerError("fixup source page is outside the object page map");

      Expected<std::vector<uint8_t>> record =
          encodeFixupRecord(fixup, static_cast<int32_t>(pageOffset),
                            moduleOrdinals, procedureOffsets);
      if (!record)
        return record.takeError();
      pageFixups[logicalPage].push_back(
          {static_cast<int32_t>(pageOffset), std::move(*record)});
    }
  }

  std::vector<uint32_t> fixupPageOffsets;
  std::vector<uint8_t> fixupRecords;
  fixupPageOffsets.reserve(totalPages + 1);
  uint64_t recordOffset = 0;
  for (std::vector<EncodedFixup> &page : pageFixups) {
    std::stable_sort(page.begin(), page.end(),
                     [](const EncodedFixup &left, const EncodedFixup &right) {
                       return left.sourceOffset < right.sourceOffset;
                     });
    if (recordOffset > UINT32_MAX)
      return writerError("fixup records exceed 32 bits");
    fixupPageOffsets.push_back(static_cast<uint32_t>(recordOffset));
    for (EncodedFixup &fixup : page) {
      recordOffset += fixup.bytes.size();
      if (recordOffset > UINT32_MAX)
        return writerError("fixup records exceed 32 bits");
      fixupRecords.insert(fixupRecords.end(), fixup.bytes.begin(),
                          fixup.bytes.end());
    }
  }
  fixupPageOffsets.push_back(static_cast<uint32_t>(recordOffset));

  std::vector<uint8_t> objectPageMap;
  objectPageMap.reserve(totalPages * 4);
  for (uint32_t page = 1; page <= totalPages; ++page) {
    append8(objectPageMap, static_cast<uint8_t>(page >> 16));
    append8(objectPageMap, static_cast<uint8_t>(page >> 8));
    append8(objectPageMap, static_cast<uint8_t>(page));
    append8(objectPageMap, PageValid);
  }

  std::vector<uint8_t> file(HeaderOffset + HeaderSize, 0);
  // Deterministic DOS stub copied from the conventional LE/PE message stub.
  patch16(file, 0, 0x5A4D);
  patch16(file, 8, 4);       // Header size in paragraphs.
  patch16(file, 12, 0xFFFF); // Maximum allocation.
  patch16(file, 16, 0x00B8); // Stack pointer.
  patch16(file, 24, 0x0040); // DOS relocation table offset.
  patch32(file, 0x3C, HeaderOffset);
  const uint8_t dosCode[] = {0x0E, 0x1F, 0xBA, 0x0E, 0x00, 0xB4, 0x09,
                             0xCD, 0x21, 0xB8, 0x01, 0x4C, 0xCD, 0x21};
  std::copy(std::begin(dosCode), std::end(dosCode), file.begin() + 0x40);
  const char dosMessage[] = "This program cannot be run in DOS mode.\r\n$";
  std::copy(std::begin(dosMessage), std::end(dosMessage) - 1,
            file.begin() + 0x4E);

  size_t cursor = file.size();
  auto objectTableOffset = relativeHeaderOffset(cursor);
  if (!objectTableOffset)
    return objectTableOffset.takeError();
  for (size_t i = 0; i < image.objects.size(); ++i) {
    const Object &object = image.objects[i];
    append32(file, object.virtualSize);
    append32(file, object.base);
    append32(file, object.flags);
    append32(file, objectLayouts[i].mapIndex);
    append32(file, objectLayouts[i].mapSize);
    append32(file, 0);
  }

  cursor = file.size();
  auto objectMapOffset = relativeHeaderOffset(cursor);
  if (!objectMapOffset)
    return objectMapOffset.takeError();
  file.insert(file.end(), objectPageMap.begin(), objectPageMap.end());

  cursor = file.size();
  auto residentNameOffset = relativeHeaderOffset(cursor);
  if (!residentNameOffset)
    return residentNameOffset.takeError();
  appendNamedOrdinal(file, image.moduleName, 0);
  append8(file, 0);

  cursor = file.size();
  auto entryTableOffset = relativeHeaderOffset(cursor);
  if (!entryTableOffset)
    return entryTableOffset.takeError();
  if (Error error = appendEntryTable(file, entries))
    return std::move(error);

  cursor = file.size();
  auto fixupPageOffset = relativeHeaderOffset(cursor);
  if (!fixupPageOffset)
    return fixupPageOffset.takeError();
  for (uint32_t offset : fixupPageOffsets)
    append32(file, offset);

  cursor = file.size();
  auto fixupRecordOffset = relativeHeaderOffset(cursor);
  if (!fixupRecordOffset)
    return fixupRecordOffset.takeError();
  file.insert(file.end(), fixupRecords.begin(), fixupRecords.end());

  cursor = file.size();
  auto importModuleOffset = relativeHeaderOffset(cursor);
  if (!importModuleOffset)
    return importModuleOffset.takeError();
  for (const std::string &module : importModules)
    appendName(file, module);

  uint32_t importProcedureOffset = *importModuleOffset;
  if (!importModules.empty()) {
    cursor = file.size();
    auto procedureTableOffset = relativeHeaderOffset(cursor);
    if (!procedureTableOffset)
      return procedureTableOffset.takeError();
    importProcedureOffset = *procedureTableOffset;
    append8(file, 0); // Required null procedure-name entry.
    for (const std::string &name : importNames)
      appendName(file, name);
  }

  cursor = file.size();
  auto fixupSectionEnd = relativeHeaderOffset(cursor);
  if (!fixupSectionEnd)
    return fixupSectionEnd.takeError();

  uint64_t pageOffset64 =
      (static_cast<uint64_t>(cursor) + 511) & ~uint64_t(511);
  if (pageOffset64 > UINT32_MAX)
    return writerError("LE data page offset exceeds 32 bits");
  uint32_t pageOffset = static_cast<uint32_t>(pageOffset64);
  file.resize(pageOffset, 0);

  uint64_t writtenPages = 0;
  uint32_t lastPageSize = PageSize;
  for (const Object &object : image.objects) {
    size_t offset = 0;
    while (offset < object.contents.size()) {
      size_t size = std::min<size_t>(PageSize, object.contents.size() - offset);
      file.insert(file.end(), object.contents.begin() + offset,
                  object.contents.begin() + offset + size);
      ++writtenPages;
      lastPageSize = static_cast<uint32_t>(size);
      offset += size;

      if (writtenPages < totalPages)
        file.resize(file.size() + PageSize - size, 0);
    }
  }
  if (writtenPages != totalPages)
    return writerError("internal error while laying out object pages");

  uint32_t nonResidentNameOffset = 0;
  uint32_t nonResidentNameSize = 0;
  bool hasNamedExports = llvm::any_of(
      entries, [](const Entry &entry) { return !entry.name.empty(); });
  if (!image.description.empty() || hasNamedExports) {
    if (file.size() > UINT32_MAX)
      return writerError("non-resident names offset exceeds 32 bits");
    nonResidentNameOffset = static_cast<uint32_t>(file.size());
    if (!image.description.empty())
      appendNamedOrdinal(file, image.description, 0);
    for (const Entry &entry : entries)
      if (!entry.name.empty())
        appendNamedOrdinal(file, entry.name, entry.ordinal);
    append8(file, 0);
    if (file.size() - nonResidentNameOffset > UINT32_MAX)
      return writerError("non-resident names table exceeds 32 bits");
    nonResidentNameSize =
        static_cast<uint32_t>(file.size() - nonResidentNameOffset);
  }

  uint32_t versionResourceOffset = 0;
  uint32_t versionResourceLength = 0;
  if (!image.versionResource.empty()) {
    if (file.size() > UINT32_MAX || image.versionResource.size() > UINT32_MAX)
      return writerError("version resource range exceeds 32 bits");
    versionResourceOffset = static_cast<uint32_t>(file.size());
    versionResourceLength = static_cast<uint32_t>(image.versionResource.size());
    file.insert(file.end(), image.versionResource.begin(),
                image.versionResource.end());
  }
  if (file.size() > UINT32_MAX)
    return writerError("LE image exceeds 32-bit file offsets");

  uint64_t mzPages = (static_cast<uint64_t>(pageOffset) + 511) / 512;
  uint16_t mzLastBytes = static_cast<uint16_t>(pageOffset % 512);
  if (mzPages > UINT16_MAX)
    return writerError("DOS stub extent exceeds the MZ header range");
  patch16(file, 2, mzLastBytes);
  patch16(file, 4, static_cast<uint16_t>(mzPages));

  size_t header = HeaderOffset;
  patch16(file, header + 0x00, 0x454C); // LE
  file[header + 0x02] = 0;
  file[header + 0x03] = 0;
  patch32(file, header + 0x04, 0); // Format level.
  patch16(file, header + 0x08, 2); // 80386.
  patch16(file, header + 0x0A, 4); // Windows 386.
  patch32(file, header + 0x0C, 0);
  patch32(file, header + 0x10,
          image.dynamic ? ModuleFlagsDynamic : ModuleFlagsStatic);
  patch32(file, header + 0x14, static_cast<uint32_t>(totalPages));
  patch32(file, header + 0x18, 0); // No module start entry.
  patch32(file, header + 0x1C, 0);
  patch32(file, header + 0x20, 0); // No stack object.
  patch32(file, header + 0x24, 0);
  patch32(file, header + 0x28, PageSize);
  patch32(file, header + 0x2C, lastPageSize);

  // The fixup section ends before the alignment gap preceding the data pages.
  uint64_t fixupSize64 =
      static_cast<uint64_t>(*fixupSectionEnd) - *fixupPageOffset;
  if (fixupSize64 > UINT32_MAX)
    return writerError("LE fixup section exceeds 32 bits");

  uint64_t loaderSize64 =
      static_cast<uint64_t>(*fixupPageOffset) - *objectTableOffset;
  if (loaderSize64 > UINT32_MAX)
    return writerError("LE loader section exceeds 32 bits");

  patch32(file, header + 0x30, static_cast<uint32_t>(fixupSize64));
  patch32(file, header + 0x34, 0);
  patch32(file, header + 0x38, static_cast<uint32_t>(loaderSize64));
  patch32(file, header + 0x3C, 0);
  patch32(file, header + 0x40, *objectTableOffset);
  patch32(file, header + 0x44, static_cast<uint32_t>(image.objects.size()));
  patch32(file, header + 0x48, *objectMapOffset);
  patch32(file, header + 0x4C, 0);
  patch32(file, header + 0x50, 0); // No LE resource table; VxD uses winres.
  patch32(file, header + 0x54, 0);
  patch32(file, header + 0x58, *residentNameOffset);
  patch32(file, header + 0x5C, *entryTableOffset);
  patch32(file, header + 0x60, 0);
  patch32(file, header + 0x64, 0);
  patch32(file, header + 0x68, *fixupPageOffset);
  patch32(file, header + 0x6C, *fixupRecordOffset);
  patch32(file, header + 0x70, *importModuleOffset);
  patch32(file, header + 0x74, static_cast<uint32_t>(importModules.size()));
  patch32(file, header + 0x78, importProcedureOffset);
  patch32(file, header + 0x7C, 0);
  patch32(file, header + 0x80, pageOffset); // File-relative data page offset.
  patch32(file, header + 0x84, static_cast<uint32_t>(preloadPages));
  patch32(file, header + 0x88, nonResidentNameOffset); // File-relative.
  patch32(file, header + 0x8C, nonResidentNameSize);
  patch32(file, header + 0x90, 0);
  patch32(file, header + 0x94, 0);
  patch32(file, header + 0x98, 0);
  patch32(file, header + 0x9C, 0);
  patch32(file, header + 0xA0, 0);
  patch32(file, header + 0xA4, 0);
  patch32(file, header + 0xA8, 0);
  patch32(file, header + 0xAC, 0);
  patch32(file, header + ResourceOffsetField, versionResourceOffset);
  patch32(file, header + ResourceLengthField, versionResourceLength);
  patch16(file, header + DeviceIdField, image.deviceId);
  patch16(file, header + DDKVersionField, image.ddkVersion);

  return file;
}
} // namespace lld::coff::le
