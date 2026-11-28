//===- VxD.cpp ------------------------------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "COFFLinkerContext.h"
#include "InputFiles.h"
#include "LEWriter.h"
#include "Symbols.h"
#include "Writer.h"
#include "lld/Common/ErrorHandler.h"
#include "llvm/ADT/DenseMap.h"
#include "llvm/ADT/STLExtras.h"
#include "llvm/BinaryFormat/COFF.h"
#include "llvm/Support/Endian.h"
#include "llvm/Support/FileOutputBuffer.h"
#include "llvm/Support/Format.h"
#include "llvm/Support/MathExtras.h"
#include <algorithm>

using namespace llvm;
using namespace llvm::COFF;
using namespace llvm::support::endian;

namespace lld::coff {
namespace {
constexpr uint32_t lePageSize = 4096;
constexpr uint32_t leReadable = 0x0001;
constexpr uint32_t leWritable = 0x0002;
constexpr uint32_t leExecutable = 0x0004;
constexpr uint32_t leDiscardable = 0x0010;
constexpr uint32_t leShared = 0x0020;
constexpr uint32_t lePreload = 0x0040;
constexpr uint32_t leResident = 0x0200;
constexpr uint32_t leDefault32Bit = 0x2000;
constexpr uint32_t leConforming = 0x4000;
constexpr size_t ddbSize = 0x3c;

struct Location {
  uint16_t object;
  uint32_t offset;
};

struct ObjectGroup {
  StringRef name;
  uint32_t flags;
  bool initialized;
  SmallVector<Chunk *> chunks;
};

class VxDWriter {
public:
  explicit VxDWriter(COFFLinkerContext &ctx) : ctx(ctx) {}
  void run();

private:
  bool layout();
  bool collectEntries();
  bool relocate();
  std::optional<Location> locate(Symbol *symbol) const;

  COFFLinkerContext &ctx;
  DenseMap<const Chunk *, Location> locations;
  le::Image image;
};

bool VxDWriter::layout() {
  std::vector<ObjectGroup> groups;
  for (Chunk *chunk : ctx.driver.getChunks()) {
    StringRef name;
    bool discardable = false;
    if (auto *section = dyn_cast<SectionChunk>(chunk)) {
      if (!section->live || section->isCodeView() || section->isDWARF() ||
          (section->header->Characteristics &
           (IMAGE_SCN_LNK_INFO | IMAGE_SCN_LNK_REMOVE)))
        continue;
      name = section->getSectionName();
      discardable =
          section->header->Characteristics & IMAGE_SCN_MEM_DISCARDABLE;
    } else if (auto *common = dyn_cast<CommonChunk>(chunk)) {
      if (!common->live)
        continue;
      name = ".bss";
    } else {
      Err(ctx) << "unsupported synthetic chunk in VxD output: "
               << chunk->getDebugName();
      return false;
    }

    StringRef base = name.split('$').first;
    if (base == ".idata" || base == ".edata" || base == ".rsrc" ||
        base == ".tls" || base == ".CRT" || base == ".pdata" ||
        base == ".xdata") {
      if (!chunk->getSize())
        continue;
      Err(ctx) << "PE section " << name << " is incompatible with /VXD";
      return false;
    }

    uint32_t characteristics = chunk->getOutputCharacteristics();
    uint32_t flags = leDefault32Bit;
    if (characteristics & IMAGE_SCN_MEM_READ)
      flags |= leReadable;
    if (characteristics & IMAGE_SCN_MEM_WRITE)
      flags |= leWritable;
    if (characteristics & IMAGE_SCN_MEM_EXECUTE)
      flags |= leExecutable;
    // The Windows 95 loaders expect data objects to be shared, including
    // read-only data. The dynamic loader also expects writable code to be
    // shared.
    if ((characteristics & IMAGE_SCN_MEM_SHARED) || !(flags & leExecutable) ||
        (ctx.config.vxdDynamic && (flags & leWritable)))
      flags |= leShared;
    if (discardable)
      flags |= leDiscardable;

    auto config = ctx.config.vxdSections.find(name);
    if (config == ctx.config.vxdSections.end())
      config = ctx.config.vxdSections.find(base);
    if (config != ctx.config.vxdSections.end()) {
      const VxDSectionFlags &section = config->second;
      if (section.preload)
        flags |= lePreload;
      if (section.discardable)
        flags |= leDiscardable;
      else
        flags &= ~leDiscardable;
      if (section.locked)
        flags |= lePreload | leResident;
      if (section.shared)
        flags |= leShared;
      if (section.conforming)
        flags |= leConforming;
      if (!section.className.empty())
        base = section.className;
    } else if (base == "_LTEXT" || base == "_LDATA") {
      flags |= lePreload;
    } else if (base == "_ITEXT" || base == "_IDATA") {
      flags |= leDiscardable;
    }

    bool initialized = chunk->hasData;
    auto group = llvm::find_if(groups, [&](const ObjectGroup &candidate) {
      return candidate.name == base && candidate.flags == flags &&
             candidate.initialized == initialized;
    });
    if (group == groups.end()) {
      groups.push_back({base, flags, initialized, {}});
      group = std::prev(groups.end());
    }
    group->chunks.push_back(chunk);
  }

  // Put all preload pages before demand-loaded pages in the file.
  std::stable_partition(
      groups.begin(), groups.end(),
      [](const ObjectGroup &group) { return group.flags & lePreload; });
  for (ObjectGroup &group : groups) {
    if (llvm::none_of(group.chunks,
                      [](const Chunk *chunk) { return chunk->getSize(); }))
      continue;
    if (image.objects.size() == UINT16_MAX) {
      Err(ctx) << "too many LE objects in VxD output";
      return false;
    }
    auto name = [](const Chunk *chunk) {
      return isa<CommonChunk>(chunk) ? StringRef(".bss")
                                     : chunk->getSectionName();
    };
    llvm::stable_sort(group.chunks, [&](const Chunk *a, const Chunk *b) {
      return name(a) < name(b);
    });

    le::Object object;
    object.flags = group.flags;
    uint16_t objectNumber = image.objects.size() + 1;
    for (Chunk *chunk : group.chunks) {
      if (chunk->getAlignment() > lePageSize) {
        Err(ctx) << "VxD section " << name(chunk)
                 << " requires more than 4096-byte alignment";
        return false;
      }
      uint64_t start =
          alignTo(uint64_t(object.virtualSize), chunk->getAlignment());
      if (start > UINT32_MAX || chunk->getSize() > UINT32_MAX - start) {
        Err(ctx) << "VxD object " << group.name << " exceeds the LE size limit";
        return false;
      }
      locations.try_emplace(chunk, Location{objectNumber, uint32_t(start)});
      object.virtualSize = start + chunk->getSize();
      if (group.initialized) {
        ArrayRef<uint8_t> contents = cast<SectionChunk>(chunk)->getContents();
        if (contents.size() != chunk->getSize()) {
          Err(ctx) << "invalid size for initialized VxD section "
                   << name(chunk);
          return false;
        }
        object.contents.resize(object.virtualSize);
        llvm::copy(contents, object.contents.begin() + start);
      }
    }
    image.objects.push_back(std::move(object));
  }
  return true;
}

std::optional<Location> VxDWriter::locate(Symbol *sym) const {
  const Chunk *chunk;
  uint32_t value = 0;
  if (auto *regular = dyn_cast_or_null<DefinedRegular>(sym)) {
    if (!regular->data)
      return std::nullopt;
    chunk = regular->getChunk();
    value = regular->getValue();
  } else if (auto *common = dyn_cast_or_null<DefinedCommon>(sym)) {
    chunk = common->getChunk();
  } else {
    return std::nullopt;
  }
  auto location = locations.find(chunk);
  if (location == locations.end() || value > chunk->getSize())
    return std::nullopt;
  return Location{location->second.object, location->second.offset + value};
}

bool VxDWriter::collectEntries() {
  bool foundDDB = false;
  for (const Export &exported : ctx.symtab.exports) {
    if (!exported.forwardTo.empty()) {
      Err(ctx) << "forwarded VxD export " << exported.name << " is unsupported";
      return false;
    }
    auto location = locate(exported.sym);
    if (!location) {
      Err(ctx) << "VxD export " << exported.name
               << " is outside a loadable section";
      return false;
    }
    image.entries.push_back({exported.ordinal, location->object,
                             location->offset,
                             exported.noname ? "" : exported.exportName.str()});
    if (exported.ordinal != 1)
      continue;
    if (foundDDB) {
      Err(ctx) << "multiple VxD exports use ordinal 1";
      return false;
    }
    foundDDB = true;
    auto *symbol = dyn_cast<DefinedRegular>(exported.sym);
    const le::Object &object = image.objects[location->object - 1];
    if (!symbol || !symbol->getChunk()->hasData ||
        symbol->getChunk()->getSize() - symbol->getValue() < ddbSize) {
      Err(ctx) << "VxD export at ordinal 1 requires a complete initialized "
                  "Device Descriptor Block (DDB)";
      return false;
    }
    const uint8_t *ddb = object.contents.data() + location->offset;
    image.ddkVersion = read16le(ddb + 4);
    image.deviceId = read16le(ddb + 6);
    StringRef name(reinterpret_cast<const char *>(ddb + 12), 8);
    name = name.split('\0').first.rtrim(' ');
    if (name.empty()) {
      Err(ctx) << "VxD Device Descriptor Block has an empty name";
      return false;
    }
    if (!ctx.config.vxdName.empty() &&
        !name.equals_insensitive(ctx.config.vxdName)) {
      Err(ctx) << "VxD module name " << ctx.config.vxdName
               << " disagrees with Device Descriptor Block name " << name;
      return false;
    }
    image.moduleName = name.str();
  }
  if (!foundDDB)
    Err(ctx) << "VxD requires a Device Descriptor Block export at ordinal 1";
  return foundDDB;
}

bool VxDWriter::relocate() {
  for (Chunk *chunk : ctx.driver.getChunks()) {
    auto *section = dyn_cast<SectionChunk>(chunk);
    auto position = locations.find(chunk);
    if (!section || position == locations.end())
      continue;
    Location source = position->second;
    le::Object &object = image.objects[source.object - 1];
    for (const llvm::object::coff_relocation &rel : section->getRelocs()) {
      if (rel.Type == IMAGE_REL_I386_ABSOLUTE)
        continue;
      const auto *coff = section->file->getCOFFObj();
      ArrayRef<Symbol *> symbols = section->file->getSymbols();
      Symbol *symbol = rel.SymbolTableIndex < symbols.size()
                           ? symbols[rel.SymbolTableIndex]
                           : nullptr;
      auto diagnose = [&](StringRef reason) {
        Err(ctx) << toString(section->file) << ": VxD relocation "
                 << coff->getRelocationTypeName(rel.Type) << " in "
                 << section->getSectionName() << "+"
                 << format_hex(rel.VirtualAddress, 3) << " against "
                 << (symbol ? symbol->getName() : "<invalid symbol>") << ": "
                 << reason;
      };
      bool relative = rel.Type == IMAGE_REL_I386_REL32;
      if (!relative && rel.Type != IMAGE_REL_I386_DIR32) {
        diagnose("unsupported relocation type");
        return false;
      }
      if (!section->hasData ||
          uint64_t(rel.VirtualAddress) + 4 > section->getContents().size()) {
        diagnose("relocation source is outside initialized section bytes");
        return false;
      }
      if (!symbol) {
        diagnose("invalid relocation symbol");
        return false;
      }
      uint32_t offset = source.offset + rel.VirtualAddress;
      // COFF stores the addend in the input section. Read the original bytes
      // even when the output field has already been rewritten.
      int32_t addend =
          read32le(section->getContents().data() + rel.VirtualAddress);
      uint8_t *field = object.contents.data() + offset;
      le::Fixup fixup;
      fixup.object = source.object;
      fixup.offset = offset;
      fixup.relative = relative;
      fixup.addend = addend;
      auto imported = ctx.config.vxdImports.find(symbol->getName());
      if (imported != ctx.config.vxdImports.end()) {
        const VxDImport &binding = imported->second;
        le::Import import;
        import.module = binding.module;
        if (binding.byOrdinal)
          import.entry = binding.ordinal;
        else
          import.entry = binding.name;
        fixup.import = std::move(import);
      } else if (auto *absolute = dyn_cast<DefinedAbsolute>(symbol)) {
        if (relative || absolute->getVA() > UINT32_MAX) {
          diagnose("cannot encode this absolute symbol");
          return false;
        }
        write32le(field, uint32_t(absolute->getVA()) + uint32_t(addend));
        continue;
      } else {
        auto target = locate(symbol);
        if (!target) {
          diagnose("target is outside a loadable section");
          return false;
        }
        if (relative && target->object == source.object) {
          int64_t displacement = int64_t(target->offset) + addend - offset - 4;
          if (!isInt<32>(displacement)) {
            diagnose("same-object REL32 displacement is out of range");
            return false;
          }
          write32le(field, displacement);
          continue;
        }
        fixup.targetObject = target->object;
        fixup.targetOffset = target->offset;
      }
      write32le(field, 0);
      image.fixups.push_back(std::move(fixup));
    }
  }
  return true;
}

void VxDWriter::run() {
  if (ctx.config.machine != I386) {
    Err(ctx) << "VxD output requires i386 COFF inputs";
    return;
  }
  image.description = ctx.config.vxdDescription;
  image.dynamic = ctx.config.vxdDynamic;
  image.versionResource = ctx.config.vxdVersionResource;
  if (!layout() || !collectEntries() || !relocate())
    return;
  auto bytes = le::write(image);
  if (!bytes) {
    Err(ctx) << "cannot write VxD: " << toString(bytes.takeError());
    return;
  }
  auto buffer = FileOutputBuffer::create(ctx.config.outputFile, bytes->size());
  if (!buffer) {
    Err(ctx) << toString(buffer.takeError());
    return;
  }
  llvm::copy(*bytes, (*buffer)->getBufferStart());
  if (Error err = (*buffer)->commit())
    Err(ctx) << toString(std::move(err));
}
} // namespace

void writeVxDResult(COFFLinkerContext &ctx) { VxDWriter(ctx).run(); }
} // namespace lld::coff
