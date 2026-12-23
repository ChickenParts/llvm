//===- Writer.cpp ---------------------------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "Writer.h"
#include "ConcatOutputSection.h"
#include "Config.h"
#include "InputFiles.h"
#include "InputSection.h"
#include "LinkerOptimizationHints.h"
#include "MapFile.h"
#include "OutputSection.h"
#include "OutputSegment.h"
#include "Relocations.h"
#include "SectionPriorities.h"
#include "SymbolTable.h"
#include "Symbols.h"
#include "SyntheticSections.h"
#include "Target.h"
#include "UnwindInfoSection.h"

#include "lld/Common/Arrays.h"
#include "lld/Common/CommonLinkerContext.h"
#include "llvm/ADT/DenseMap.h"
#include "llvm/ADT/STLExtras.h"
#include "lld/Common/Parallel.h"
#include "llvm/BinaryFormat/MachO.h"
#include "llvm/Config/llvm-config.h"
#include "llvm/Support/Compiler.h"
#include "llvm/Support/Parallel.h"
#include "llvm/Support/Path.h"
#include "llvm/Support/TimeProfiler.h"
#include "llvm/Support/thread.h"
#include "llvm/Support/xxhash.h"

#include <algorithm>
#include <cstring>
#include <map>
#include <tuple>
#include <vector>

using namespace llvm;
using namespace llvm::MachO;
using namespace llvm::sys;
using namespace lld;
using namespace lld::macho;

namespace {
class LCUuid;

class Writer {
public:
  Writer() : buffer(errorHandler().outputBuffer) {}

  void treatSpecialUndefineds();
  void scanRelocations();
  void scanSymbols();
  template <class LP> void createOutputSections();
  template <class LP> void createLoadCommands();
  void collectFixedVMLibraries();
  void validateFixedVMReservations();
  void finalizeAddresses();
  void validateRelocatableInput();
  void finalizeRelocatableOutput();
  void finalizeLinkEditSegment();
  void assignAddresses(OutputSegment *);

  void openFile();
  void writeSections();
  void applyOptimizationHints();
  void buildFixupChains();
  void writeUuid();
  void writeCodeSignature();
  void writeOutputFile();

  template <class LP> void run();

  std::unique_ptr<FileOutputBuffer> &buffer;
  uint64_t addr = 0;
  uint64_t fileOff = 0;
  uint64_t objectFileOffBase = 0;
  MachHeaderSection *header = nullptr;
  StringTableSection *stringTableSection = nullptr;
  SymtabSection *symtabSection = nullptr;
  IndirectSymtabSection *indirectSymtabSection = nullptr;
  CodeSignatureSection *codeSignatureSection = nullptr;
  DataInCodeSection *dataInCodeSection = nullptr;
  FunctionStartsSection *functionStartsSection = nullptr;

  LCUuid *uuidCommand = nullptr;
  OutputSegment *linkEditSegment = nullptr;
  std::vector<FixedVMLibraryInfo> fixedVMLibraries;
  DenseMap<OutputSection *, std::vector<relocation_info>> objectRelocations;
};

// LC_DYLD_INFO_ONLY stores the offsets of symbol import/export information.
class LCDyldInfo final : public LoadCommand {
public:
  LCDyldInfo(RebaseSection *rebaseSection, BindingSection *bindingSection,
             WeakBindingSection *weakBindingSection,
             LazyBindingSection *lazyBindingSection,
             ExportSection *exportSection)
      : rebaseSection(rebaseSection), bindingSection(bindingSection),
        weakBindingSection(weakBindingSection),
        lazyBindingSection(lazyBindingSection), exportSection(exportSection) {}

  uint32_t getSize() const override { return sizeof(dyld_info_command); }

  void writeTo(uint8_t *buf) const override {
    auto *c = reinterpret_cast<dyld_info_command *>(buf);
    c->cmd = LC_DYLD_INFO_ONLY;
    c->cmdsize = getSize();
    if (rebaseSection->isNeeded()) {
      c->rebase_off = rebaseSection->fileOff;
      c->rebase_size = rebaseSection->getFileSize();
    }
    if (bindingSection->isNeeded()) {
      c->bind_off = bindingSection->fileOff;
      c->bind_size = bindingSection->getFileSize();
    }
    if (weakBindingSection->isNeeded()) {
      c->weak_bind_off = weakBindingSection->fileOff;
      c->weak_bind_size = weakBindingSection->getFileSize();
    }
    if (lazyBindingSection->isNeeded()) {
      c->lazy_bind_off = lazyBindingSection->fileOff;
      c->lazy_bind_size = lazyBindingSection->getFileSize();
    }
    if (exportSection->isNeeded()) {
      c->export_off = exportSection->fileOff;
      c->export_size = exportSection->getFileSize();
    }
  }

  RebaseSection *rebaseSection;
  BindingSection *bindingSection;
  WeakBindingSection *weakBindingSection;
  LazyBindingSection *lazyBindingSection;
  ExportSection *exportSection;
};

class LCSubFramework final : public LoadCommand {
public:
  LCSubFramework(StringRef umbrella) : umbrella(umbrella) {}

  uint32_t getSize() const override {
    return alignToPowerOf2(sizeof(sub_framework_command) + umbrella.size() + 1,
                           target->wordSize);
  }

  void writeTo(uint8_t *buf) const override {
    auto *c = reinterpret_cast<sub_framework_command *>(buf);
    buf += sizeof(sub_framework_command);

    c->cmd = LC_SUB_FRAMEWORK;
    c->cmdsize = getSize();
    c->umbrella = sizeof(sub_framework_command);

    memcpy(buf, umbrella.data(), umbrella.size());
    buf[umbrella.size()] = '\0';
  }

private:
  const StringRef umbrella;
};

class LCFunctionStarts final : public LoadCommand {
public:
  explicit LCFunctionStarts(FunctionStartsSection *functionStartsSection)
      : functionStartsSection(functionStartsSection) {}

  uint32_t getSize() const override { return sizeof(linkedit_data_command); }

  void writeTo(uint8_t *buf) const override {
    auto *c = reinterpret_cast<linkedit_data_command *>(buf);
    c->cmd = LC_FUNCTION_STARTS;
    c->cmdsize = getSize();
    c->dataoff = functionStartsSection->fileOff;
    c->datasize = functionStartsSection->getFileSize();
  }

private:
  FunctionStartsSection *functionStartsSection;
};

class LCDataInCode final : public LoadCommand {
public:
  explicit LCDataInCode(DataInCodeSection *dataInCodeSection)
      : dataInCodeSection(dataInCodeSection) {}

  uint32_t getSize() const override { return sizeof(linkedit_data_command); }

  void writeTo(uint8_t *buf) const override {
    auto *c = reinterpret_cast<linkedit_data_command *>(buf);
    c->cmd = LC_DATA_IN_CODE;
    c->cmdsize = getSize();
    c->dataoff = dataInCodeSection->fileOff;
    c->datasize = dataInCodeSection->getFileSize();
  }

private:
  DataInCodeSection *dataInCodeSection;
};

class LCDysymtab final : public LoadCommand {
public:
  LCDysymtab(SymtabSection *symtabSection,
             IndirectSymtabSection *indirectSymtabSection)
      : symtabSection(symtabSection),
        indirectSymtabSection(indirectSymtabSection) {}

  uint32_t getSize() const override { return sizeof(dysymtab_command); }

  void writeTo(uint8_t *buf) const override {
    auto *c = reinterpret_cast<dysymtab_command *>(buf);
    c->cmd = LC_DYSYMTAB;
    c->cmdsize = getSize();

    c->ilocalsym = 0;
    c->iextdefsym = c->nlocalsym = symtabSection->getNumLocalSymbols();
    c->nextdefsym = symtabSection->getNumExternalSymbols();
    c->iundefsym = c->iextdefsym + c->nextdefsym;
    c->nundefsym = symtabSection->getNumUndefinedSymbols();

    c->indirectsymoff = indirectSymtabSection->fileOff;
    c->nindirectsyms = indirectSymtabSection->getNumSymbols();
  }

  SymtabSection *symtabSection;
  IndirectSymtabSection *indirectSymtabSection;
};

template <class LP> class LCSegment final : public LoadCommand {
public:
  LCSegment(StringRef name, OutputSegment *seg) : name(name), seg(seg) {}

  uint32_t getSize() const override {
    return sizeof(typename LP::segment_command) +
           seg->numNonHiddenSections() * sizeof(typename LP::section);
  }

  void writeTo(uint8_t *buf) const override {
    using SegmentCommand = typename LP::segment_command;
    using SectionHeader = typename LP::section;

    auto *c = reinterpret_cast<SegmentCommand *>(buf);
    buf += sizeof(SegmentCommand);

    c->cmd = LP::segmentLCType;
    c->cmdsize = getSize();
    memcpy(c->segname, name.data(), name.size());
    c->fileoff = seg->fileOff;
    c->maxprot = seg->maxProt;
    c->initprot = seg->initProt;

    c->vmaddr = seg->addr;
    c->vmsize = seg->vmSize;
    c->filesize = seg->fileSize;
    c->nsects = seg->numNonHiddenSections();
    c->flags = seg->flags;

    for (const OutputSection *osec : seg->getSections()) {
      if (osec->isHidden())
        continue;

      auto *sectHdr = reinterpret_cast<SectionHeader *>(buf);
      buf += sizeof(SectionHeader);

      memcpy(sectHdr->sectname, osec->name.data(), osec->name.size());
      memcpy(sectHdr->segname, name.data(), name.size());

      sectHdr->addr = osec->addr;
      sectHdr->offset = osec->fileOff;
      sectHdr->align = Log2_32(osec->align);
      sectHdr->flags = target->isNeXTStatic()
                           ? osec->flags &
                                 ~(S_ATTR_PURE_INSTRUCTIONS |
                                   S_ATTR_SOME_INSTRUCTIONS)
                           : osec->flags;
      sectHdr->size = osec->getSize();
      sectHdr->reserved1 = osec->reserved1;
      sectHdr->reserved2 = osec->reserved2;
      sectHdr->reloff = osec->relocationFileOff;
      sectHdr->nreloc = osec->relocationCount;
    }
  }

private:
  StringRef name;
  OutputSegment *seg;
};

template <class LP> class LCObjectSegment final : public LoadCommand {
public:
  explicit LCObjectSegment(ArrayRef<OutputSegment *> segments)
      : segments(segments) {}

  uint32_t getSize() const override {
    uint32_t sectionCount = 0;
    for (const OutputSegment *seg : segments)
      sectionCount += seg->numNonHiddenSections();
    return sizeof(typename LP::segment_command) +
           sectionCount * sizeof(typename LP::section);
  }

  void writeTo(uint8_t *buf) const override {
    using SegmentCommand = typename LP::segment_command;
    using SectionHeader = typename LP::section;
    auto *command = reinterpret_cast<SegmentCommand *>(buf);
    buf += sizeof(SegmentCommand);
    memset(command, 0, sizeof(*command));
    command->cmd = LP::segmentLCType;
    command->cmdsize = getSize();
    command->vmaddr = 0;
    command->vmsize = 0;
    command->fileoff = 0;
    command->filesize = 0;
    command->maxprot = VM_PROT_READ | VM_PROT_WRITE | VM_PROT_EXECUTE;
    command->initprot = command->maxprot;
    command->flags = 0;

    const OutputSegment *first = nullptr;
    const OutputSegment *last = nullptr;
    uint32_t sectionCount = 0;
    for (const OutputSegment *seg : segments) {
      if (!seg->numNonHiddenSections())
        continue;
      if (!first)
        first = seg;
      last = seg;
      for (const OutputSection *osec : seg->getSections()) {
        if (osec->isHidden())
          continue;
        auto *section = reinterpret_cast<SectionHeader *>(buf);
        buf += sizeof(SectionHeader);
        memcpy(section->sectname, osec->name.data(), osec->name.size());
        memcpy(section->segname, seg->name.data(), seg->name.size());
        section->addr = osec->addr;
        section->size = osec->getSize();
        section->offset = osec->fileOff;
        section->align = Log2_32(osec->align);
        section->reloff = osec->relocationFileOff;
        section->nreloc = osec->relocationCount;
        section->flags = target->isNeXTStatic()
                             ? osec->flags &
                                   ~(S_ATTR_PURE_INSTRUCTIONS |
                                     S_ATTR_SOME_INSTRUCTIONS)
                             : osec->flags;
        section->reserved1 = osec->reserved1;
        section->reserved2 = osec->reserved2;
        ++sectionCount;
      }
    }
    command->nsects = sectionCount;
    if (first && last) {
      command->fileoff = first->fileOff;
      command->filesize = last->fileOff + last->fileSize - first->fileOff;
      command->vmsize = last->addr + last->vmSize;
    }
  }

private:
  ArrayRef<OutputSegment *> segments;
};

class LCLoadFVMLib final : public LoadCommand {
public:
  explicit LCLoadFVMLib(const FixedVMLibraryInfo &library)
      : library(library) {}

  uint32_t getSize() const override {
    return static_cast<uint32_t>(sizeof(fvmlib_command) +
                                 alignTo(library.name.size() + 1, 4));
  }

  void writeTo(uint8_t *buf) const override {
    memset(buf, 0, getSize());
    target->write32(buf, LC_LOADFVMLIB);
    target->write32(buf + 4, getSize());
    target->write32(buf + 8, sizeof(fvmlib_command));
    target->write32(buf + 12, library.minorVersion);
    target->write32(buf + 16, library.headerAddress);
    memcpy(buf + sizeof(fvmlib_command), library.name.data(),
           library.name.size());
  }

private:
  const FixedVMLibraryInfo &library;
};

class LCMain final : public LoadCommand {
  uint32_t getSize() const override {
    return sizeof(structs::entry_point_command);
  }

  void writeTo(uint8_t *buf) const override {
    auto *c = reinterpret_cast<structs::entry_point_command *>(buf);
    c->cmd = LC_MAIN;
    c->cmdsize = getSize();

    if (config->entry->isInStubs())
      c->entryoff =
          in.stubs->fileOff + config->entry->stubsIndex * target->stubSize;
    else
      c->entryoff = config->entry->getVA() - in.header->addr;

    c->stacksize = 0;
  }
};

template <class LP> class LCSymtab final : public LoadCommand {
public:
  LCSymtab(SymtabSection *symtabSection, StringTableSection *stringTableSection)
      : symtabSection(symtabSection), stringTableSection(stringTableSection) {}

  uint32_t getSize() const override {
    return sizeof(typename LP::symtab_command);
  }

  void writeTo(uint8_t *buf) const override {
    auto *c = reinterpret_cast<typename LP::symtab_command *>(buf);
    c->cmd = LC_SYMTAB;
    c->cmdsize = getSize();
    c->symoff = symtabSection->fileOff;
    c->nsyms = symtabSection->getNumSymbols();
    c->stroff = stringTableSection->fileOff;
    c->strsize = stringTableSection->getFileSize();
  }

  SymtabSection *symtabSection = nullptr;
  StringTableSection *stringTableSection = nullptr;
};

// NeXTSTEP's loader takes the initial PC from the M68k register thread state,
// unlike modern Mach-O loaders which use LC_MAIN's file offset.
class LCUnixThread final : public LoadCommand {
public:
  uint32_t getSize() const override {
    return 8 + 8 + NeXT_THREAD_STATE_REGS_COUNT * sizeof(uint32_t);
  }

  void writeTo(uint8_t *buf) const override {
    target->write32(buf, LC_UNIXTHREAD);
    target->write32(buf + 4, getSize());
    target->write32(buf + 8, NeXT_THREAD_STATE_REGS);
    target->write32(buf + 12, NeXT_THREAD_STATE_REGS_COUNT);
    memset(buf + 16, 0, NeXT_THREAD_STATE_REGS_COUNT * sizeof(uint32_t));
    target->write32(
        buf + 16 + (NeXT_THREAD_STATE_REGS_COUNT - 1) * sizeof(uint32_t),
        config->entry ? config->entry->getVA() : config->preloadEntry);
  }
};

// There are several dylib load commands that share the same structure:
//   * LC_LOAD_DYLIB
//   * LC_ID_DYLIB
//   * LC_REEXPORT_DYLIB
class LCDylib final : public LoadCommand {
public:
  LCDylib(LoadCommandType type, StringRef path,
          uint32_t compatibilityVersion = 0, uint32_t currentVersion = 0)
      : type(type), path(path), compatibilityVersion(compatibilityVersion),
        currentVersion(currentVersion) {
    instanceCount++;
  }

  uint32_t getSize() const override {
    return alignToPowerOf2(sizeof(dylib_command) + path.size() + 1,
                           target->wordSize);
  }

  void writeTo(uint8_t *buf) const override {
    auto *c = reinterpret_cast<dylib_command *>(buf);
    buf += sizeof(dylib_command);

    c->cmd = type;
    c->cmdsize = getSize();
    c->dylib.name = sizeof(dylib_command);
    c->dylib.timestamp = 0;
    c->dylib.compatibility_version = compatibilityVersion;
    c->dylib.current_version = currentVersion;

    memcpy(buf, path.data(), path.size());
    buf[path.size()] = '\0';
  }

  static uint32_t getInstanceCount() { return instanceCount; }
  static void resetInstanceCount() { instanceCount = 0; }

private:
  LoadCommandType type;
  StringRef path;
  uint32_t compatibilityVersion;
  uint32_t currentVersion;
  static uint32_t instanceCount;
};

uint32_t LCDylib::instanceCount = 0;

class LCLoadDylinker final : public LoadCommand {
public:
  uint32_t getSize() const override {
    return alignToPowerOf2(sizeof(dylinker_command) + path.size() + 1,
                           target->wordSize);
  }

  void writeTo(uint8_t *buf) const override {
    auto *c = reinterpret_cast<dylinker_command *>(buf);
    buf += sizeof(dylinker_command);

    c->cmd = LC_LOAD_DYLINKER;
    c->cmdsize = getSize();
    c->name = sizeof(dylinker_command);

    memcpy(buf, path.data(), path.size());
    buf[path.size()] = '\0';
  }

private:
  // Recent versions of Darwin won't run any binary that has dyld at a
  // different location.
  const StringRef path = "/usr/lib/dyld";
};

class LCRPath final : public LoadCommand {
public:
  explicit LCRPath(StringRef path) : path(path) {}

  uint32_t getSize() const override {
    return alignToPowerOf2(sizeof(rpath_command) + path.size() + 1,
                           target->wordSize);
  }

  void writeTo(uint8_t *buf) const override {
    auto *c = reinterpret_cast<rpath_command *>(buf);
    buf += sizeof(rpath_command);

    c->cmd = LC_RPATH;
    c->cmdsize = getSize();
    c->path = sizeof(rpath_command);

    memcpy(buf, path.data(), path.size());
    buf[path.size()] = '\0';
  }

private:
  StringRef path;
};

class LCSubClient final : public LoadCommand {
public:
  explicit LCSubClient(StringRef client) : client(client) {}

  uint32_t getSize() const override {
    return alignToPowerOf2(sizeof(sub_client_command) + client.size() + 1,
                           target->wordSize);
  }

  void writeTo(uint8_t *buf) const override {
    auto *c = reinterpret_cast<sub_client_command *>(buf);
    buf += sizeof(sub_client_command);

    c->cmd = LC_SUB_CLIENT;
    c->cmdsize = getSize();
    c->client = sizeof(sub_client_command);

    memcpy(buf, client.data(), client.size());
    buf[client.size()] = '\0';
  }

private:
  StringRef client;
};

class LCDyldEnv final : public LoadCommand {
public:
  explicit LCDyldEnv(StringRef name) : name(name) {}

  uint32_t getSize() const override {
    return alignToPowerOf2(sizeof(dyld_env_command) + name.size() + 1,
                           target->wordSize);
  }

  void writeTo(uint8_t *buf) const override {
    auto *c = reinterpret_cast<dyld_env_command *>(buf);
    buf += sizeof(dyld_env_command);

    c->cmd = LC_DYLD_ENVIRONMENT;
    c->cmdsize = getSize();
    c->name = sizeof(dyld_env_command);

    memcpy(buf, name.data(), name.size());
    buf[name.size()] = '\0';
  }

private:
  StringRef name;
};

class LCMinVersion final : public LoadCommand {
public:
  explicit LCMinVersion(const PlatformInfo &platformInfo)
      : platformInfo(platformInfo) {}

  uint32_t getSize() const override { return sizeof(version_min_command); }

  void writeTo(uint8_t *buf) const override {
    auto *c = reinterpret_cast<version_min_command *>(buf);
    switch (platformInfo.target.Platform) {
    case PLATFORM_MACOS:
      c->cmd = LC_VERSION_MIN_MACOSX;
      break;
    case PLATFORM_IOS:
    case PLATFORM_IOSSIMULATOR:
      c->cmd = LC_VERSION_MIN_IPHONEOS;
      break;
    case PLATFORM_TVOS:
    case PLATFORM_TVOSSIMULATOR:
      c->cmd = LC_VERSION_MIN_TVOS;
      break;
    case PLATFORM_WATCHOS:
    case PLATFORM_WATCHOSSIMULATOR:
      c->cmd = LC_VERSION_MIN_WATCHOS;
      break;
    default:
      llvm_unreachable("invalid platform");
      break;
    }
    c->cmdsize = getSize();
    c->version = encodeVersion(platformInfo.target.MinDeployment);
    c->sdk = encodeVersion(platformInfo.sdk);
  }

private:
  const PlatformInfo &platformInfo;
};

class LCBuildVersion final : public LoadCommand {
public:
  explicit LCBuildVersion(const PlatformInfo &platformInfo)
      : platformInfo(platformInfo) {}

  const int ntools = 1;

  uint32_t getSize() const override {
    return sizeof(build_version_command) + ntools * sizeof(build_tool_version);
  }

  void writeTo(uint8_t *buf) const override {
    auto *c = reinterpret_cast<build_version_command *>(buf);
    c->cmd = LC_BUILD_VERSION;
    c->cmdsize = getSize();

    c->platform = static_cast<uint32_t>(platformInfo.target.Platform);
    c->minos = encodeVersion(platformInfo.target.MinDeployment);
    c->sdk = encodeVersion(platformInfo.sdk);

    c->ntools = ntools;
    auto *t = reinterpret_cast<build_tool_version *>(&c[1]);
    t->tool = TOOL_LLD;
    t->version = encodeVersion(VersionTuple(
        LLVM_VERSION_MAJOR, LLVM_VERSION_MINOR, LLVM_VERSION_PATCH));
  }

private:
  const PlatformInfo &platformInfo;
};

// Stores a unique identifier for the output file based on an MD5 hash of its
// contents. In order to hash the contents, we must first write them, but
// LC_UUID itself must be part of the written contents in order for all the
// offsets to be calculated correctly. We resolve this circular paradox by
// first writing an LC_UUID with an all-zero UUID, then updating the UUID with
// its real value later.
class LCUuid final : public LoadCommand {
public:
  uint32_t getSize() const override { return sizeof(uuid_command); }

  void writeTo(uint8_t *buf) const override {
    auto *c = reinterpret_cast<uuid_command *>(buf);
    c->cmd = LC_UUID;
    c->cmdsize = getSize();
    uuidBuf = c->uuid;
  }

  void writeUuid(uint64_t digest) const {
    // xxhash only gives us 8 bytes, so put some fixed data in the other half.
    static_assert(sizeof(uuid_command::uuid) == 16, "unexpected uuid size");
    memcpy(uuidBuf, "LLD\xa1UU1D", 8);
    memcpy(uuidBuf + 8, &digest, 8);

    // RFC 4122 conformance. We need to fix 4 bits in byte 6 and 2 bits in
    // byte 8. Byte 6 is already fine due to the fixed data we put in. We don't
    // want to lose bits of the digest in byte 8, so swap that with a byte of
    // fixed data that happens to have the right bits set.
    std::swap(uuidBuf[3], uuidBuf[8]);

    // Claim that this is an MD5-based hash. It isn't, but this signals that
    // this is not a time-based and not a random hash. MD5 seems like the least
    // bad lie we can put here.
    assert((uuidBuf[6] & 0xf0) == 0x30 && "See RFC 4122 Sections 4.2.2, 4.1.3");
    assert((uuidBuf[8] & 0xc0) == 0x80 && "See RFC 4122 Section 4.2.2");
  }

  mutable uint8_t *uuidBuf;
};

template <class LP> class LCEncryptionInfo final : public LoadCommand {
public:
  uint32_t getSize() const override {
    return sizeof(typename LP::encryption_info_command);
  }

  void writeTo(uint8_t *buf) const override {
    using EncryptionInfo = typename LP::encryption_info_command;
    auto *c = reinterpret_cast<EncryptionInfo *>(buf);
    buf += sizeof(EncryptionInfo);
    c->cmd = LP::encryptionInfoLCType;
    c->cmdsize = getSize();
    c->cryptoff = in.header->getSize();
    auto it = find_if(outputSegments, [](const OutputSegment *seg) {
      return seg->name == segment_names::text;
    });
    assert(it != outputSegments.end());
    c->cryptsize = (*it)->fileSize - c->cryptoff;
  }
};

class LCCodeSignature final : public LoadCommand {
public:
  LCCodeSignature(CodeSignatureSection *section) : section(section) {}

  uint32_t getSize() const override { return sizeof(linkedit_data_command); }

  void writeTo(uint8_t *buf) const override {
    auto *c = reinterpret_cast<linkedit_data_command *>(buf);
    c->cmd = LC_CODE_SIGNATURE;
    c->cmdsize = getSize();
    c->dataoff = static_cast<uint32_t>(section->fileOff);
    c->datasize = section->getSize();
  }

  CodeSignatureSection *section;
};

class LCExportsTrie final : public LoadCommand {
public:
  LCExportsTrie(ExportSection *section) : section(section) {}

  uint32_t getSize() const override { return sizeof(linkedit_data_command); }

  void writeTo(uint8_t *buf) const override {
    auto *c = reinterpret_cast<linkedit_data_command *>(buf);
    c->cmd = LC_DYLD_EXPORTS_TRIE;
    c->cmdsize = getSize();
    c->dataoff = section->fileOff;
    c->datasize = section->getSize();
  }

  ExportSection *section;
};

class LCChainedFixups final : public LoadCommand {
public:
  LCChainedFixups(ChainedFixupsSection *section) : section(section) {}

  uint32_t getSize() const override { return sizeof(linkedit_data_command); }

  void writeTo(uint8_t *buf) const override {
    auto *c = reinterpret_cast<linkedit_data_command *>(buf);
    c->cmd = LC_DYLD_CHAINED_FIXUPS;
    c->cmdsize = getSize();
    c->dataoff = section->fileOff;
    c->datasize = section->getSize();
  }

  ChainedFixupsSection *section;
};

} // namespace

void Writer::treatSpecialUndefineds() {
  if (config->entry)
    if (auto *undefined = dyn_cast<Undefined>(config->entry))
      treatUndefinedSymbol(*undefined, "the entry point");

  // FIXME: This prints symbols that are undefined both in input files and
  // via -u flag twice.
  for (const Symbol *sym : config->explicitUndefineds) {
    if (const auto *undefined = dyn_cast<Undefined>(sym))
      treatUndefinedSymbol(*undefined, "-u");
  }
  // Literal exported-symbol names must be defined, but glob
  // patterns need not match.
  for (const CachedHashStringRef &cachedName :
       config->exportedSymbols.literals) {
    if (const Symbol *sym = symtab->find(cachedName))
      if (const auto *undefined = dyn_cast<Undefined>(sym))
        treatUndefinedSymbol(*undefined, "-exported_symbol(s_list)");
  }
}

// Give a symbol its single non-lazy pointer slot. A GOT reference and a TLV
// reference to a thread-local both want the same value -- the address of its
// TLV descriptor -- so one __got entry serves both, and the result no longer
// depends on which reference the relocation scan reaches first.
static void addNonLazyPointerEntry(Symbol *sym) { in.got->addEntry(sym); }

LLVM_ATTRIBUTE_NOINLINE static bool
validateTlvRelocation(const Symbol *sym, const InputSection *isec,
                      const Relocation &r, const RelocAttrs &relocAttrs) {
  bool valid = true;
  auto message = [&](const Twine &diagnostic) {
    valid = false;
    return (isec->getLocation(r.offset) + ": " + relocAttrs.name +
            " relocation " + diagnostic)
        .str();
  };

  // A GOT relocation against a thread-local is valid: the slot holds the
  // address of the TLV descriptor, which is what such a reference asks for.
  // Branch and unsigned relocations can likewise refer to the descriptor via
  // a stub or pointer. ld-prime accepts all three kinds.
  //
  // A direct relocation against an imported TLV is not valid because an
  // imported descriptor has no link-time address. Conversely, a TLV
  // relocation against a symbol known not to be thread-local would interpret
  // the referent's first word as a resolver function. Keep rejecting both.
  //
  // A dynamic-lookup symbol has no defining dylib, and Mach-O cannot express
  // thread-locality on an undefined reference, so its kind is unknowable here.
  // dyld resolves it at load time; rejecting it would refuse a valid link.
  const auto *dysym = dyn_cast<DylibSymbol>(sym);
  if (dysym && dysym->isDynamicLookup())
    return true;

  const bool isTlvReloc = relocAttrs.hasAttr(RelocAttrBits::TLV);
  const bool permitsTlvDescriptor = isTlvReloc ||
                                    relocAttrs.hasAttr(RelocAttrBits::GOT) ||
                                    relocAttrs.hasAttr(RelocAttrBits::BRANCH) ||
                                    relocAttrs.hasAttr(RelocAttrBits::UNSIGNED);
  const bool isImportedTlv = dysym && dysym->isTlv();

  if (isTlvReloc && !sym->isTlv())
    error(message(Twine("requires that symbol ") + sym->getName() +
                  " be thread-local"));
  else if (isImportedTlv && !permitsTlvDescriptor)
    error(message(Twine("cannot reference imported thread-local symbol ") +
                  sym->getName() +
                  "; its TLV descriptor has no address at link time"));

  return valid;
}

static bool needsTlvValidation(const Symbol *sym,
                               const RelocAttrs &relocAttrs) {
  const auto *dysym = dyn_cast<DylibSymbol>(sym);
  return relocAttrs.hasAttr(RelocAttrBits::TLV) || (dysym && dysym->isTlv());
}

static bool validateSymbolRelocation(const Symbol *sym,
                                     const InputSection *isec,
                                     const Relocation &r,
                                     const RelocAttrs &relocAttrs) {
  return !needsTlvValidation(sym, relocAttrs) ||
         validateTlvRelocation(sym, isec, r, relocAttrs);
}

namespace {
// What a relocation against a symbol needs set up in the output.
enum class RelocPrep { None, Stub, Got, AuthGot, Binding };
} // namespace

// Only reads state, so scanRelocations() can call it from several threads.
static RelocPrep getRelocPrep(const Symbol *sym, const InputSection *isec,
                              const RelocAttrs &relocAttrs) {
  if (relocAttrs.hasAttr(RelocAttrBits::BRANCH))
    return needsBinding(sym) ? RelocPrep::Stub : RelocPrep::None;
  if (relocAttrs.hasAttr(RelocAttrBits::GOT)) {
    if (!relocAttrs.hasAttr(RelocAttrBits::POINTER) && !needsBinding(sym))
      return RelocPrep::None;
    return usesAuthGot(*isec) ? RelocPrep::AuthGot : RelocPrep::Got;
  }
  if (relocAttrs.hasAttr(RelocAttrBits::TLV))
    return needsBinding(sym) ? RelocPrep::Got : RelocPrep::None;
  if (relocAttrs.hasAttr(RelocAttrBits::UNSIGNED)) {
    // References from thread-local variable sections are treated as offsets
    // relative to the start of the referent section, and therefore have no
    // need of rebase opcodes. Authenticated pointers are pointers, not offsets.
    if (relocAttrs.hasAttr(RelocAttrBits::AUTH) ||
        !(isThreadLocalVariables(isec->getFlags()) && isa<Defined>(sym)))
      return RelocPrep::Binding;
  }
  return RelocPrep::None;
}

static void prepareSymbolRelocation(Symbol *sym, const InputSection *isec,
                                    const Relocation &r,
                                    const RelocAttrs &relocAttrs) {
  if (!sym->isLive()) {
    if (Defined *defined = dyn_cast<Defined>(sym)) {
      if (config->emitInitOffsets &&
          defined->isec()->getName() == section_names::moduleInitFunc)
        fatal(isec->getLocation(r.offset) + ": cannot reference " +
              sym->getName() +
              " defined in __mod_init_func when -init_offsets is used");
    }
    assert(false && "referenced symbol must be live");
  }

  switch (getRelocPrep(sym, isec, relocAttrs)) {
  case RelocPrep::None:
    break;
  case RelocPrep::Stub:
    in.stubs->addEntry(sym);
    break;
  case RelocPrep::Got:
    addNonLazyPointerEntry(sym);
    break;
  case RelocPrep::AuthGot:
    in.authGot->addEntry(sym);
    break;
  case RelocPrep::Binding:
    addNonLazyBindingEntries(
        sym, isec, r.offset, r.getAddend(),
        /*forceOutlineAuth=*/relocAttrs.hasAttr(RelocAttrBits::AUTH) ||
            getImplicitAuthInfo(isec, sym));
    break;
  }
}

// Scans the relocations of `isecs` in two passes. Most relocations need nothing
// set up, and finding that out is most of the work, so the first pass does it
// in parallel. What is left changes state whose order matters (stub and GOT
// indices, binding ordinals, diagnostics), so the second pass does that on this
// thread, in input order.
static void scanRelocationsIn(ArrayRef<ConcatInputSection *> isecs) {
  struct PendingReloc {
    const InputSection *isec;
    Relocation *r;
  };
  const ArrayRef<RelocAttrs> targetRelocAttrs = target->relocAttrs;
  auto chunks = split(isecs, /*chunkSize=*/4096);
  std::vector<SmallVector<PendingReloc, 0>> pending(chunks.size());

  parallelFor(0, chunks.size(), [&](size_t i) {
    // Adding a stub or GOT entry for a symbol a second time does nothing, so
    // pass on only the first relocation per chunk that asks for one.
    DenseSet<std::pair<Symbol *, unsigned>> seen;
    for (ConcatInputSection *isec : chunks[i]) {
      if (isec->shouldOmitFromOutput())
        continue;

      for (auto it = isec->relocs.begin(); it != isec->relocs.end(); ++it) {
        const RelocAttrs &relocAttrs =
            TargetInfo::getRelocAttrs(targetRelocAttrs, it->type);
        // Skip over the UNSIGNED relocation following a SUBTRAHEND -- it's just
        // there as the minuend, and doesn't have the usual UNSIGNED semantics.
        // We don't want to emit rebase opcodes for it.
        const bool isSubtrahend = relocAttrs.hasAttr(RelocAttrBits::SUBTRAHEND);
        if (isSubtrahend)
          ++it;
        Relocation &r = *it;

        // Canonicalize the referent so that later accesses in Writer won't
        // have to worry about it.
        auto *sym = dyn_cast_if_present<Symbol *>(r.referent);
        if (auto *isecRef = dyn_cast_if_present<InputSection *>(r.referent))
          r.referent = isecRef->canonical();
        if (isSubtrahend || (!sym && r.pcrel))
          continue;

        // The second pass reports undefined symbols, references to dead symbols
        // and invalid TLV relocations.
        if (sym && !isa<Undefined>(sym) && sym->isLive() &&
            !needsTlvValidation(sym, relocAttrs)) {
          RelocPrep prep = getRelocPrep(sym, isec, relocAttrs);
          if (prep == RelocPrep::None ||
              (prep != RelocPrep::Binding &&
               !seen.insert({sym, unsigned(prep)}).second))
            continue;
        }
        pending[i].push_back({isec, &r});
      }
    }
  });

  for (ArrayRef<PendingReloc> chunk : pending) {
    for (auto [isec, r] : chunk) {
      if (auto *sym = dyn_cast_if_present<Symbol *>(r->referent)) {
        const RelocAttrs &relocAttrs =
            TargetInfo::getRelocAttrs(targetRelocAttrs, r->type);
        if (auto *undefined = dyn_cast<Undefined>(sym))
          treatUndefinedSymbol(*undefined, isec, r->offset);
        // treatUndefinedSymbol() can replace sym with a DylibSymbol; re-check.
        if (!isa<Undefined>(sym) &&
            validateSymbolRelocation(sym, isec, *r, relocAttrs))
          prepareSymbolRelocation(sym, isec, *r, relocAttrs);
      } else if (config->emitChainedFixups) {
        in.chainedFixups->addRebase(isec, r->offset);
      } else {
        in.rebase->addEntry(isec, r->offset);
      }
    }
  }
}

void Writer::scanRelocations() {
  TimeTraceScope timeScope("Scan relocations");

  if (config->outputType == MH_OBJECT) {
    for (ConcatInputSection *isec : inputSections) {
      if (isec->shouldOmitFromOutput())
        continue;
      for (Relocation &r : isec->relocs)
        if (auto *referentIsec = r.referent.dyn_cast<InputSection *>())
          r.referent = referentIsec->canonical();
    }
    return;
  }
  // treatUndefinedSymbol() can add to inputSections; go around again for
  // those sections.
  for (size_t begin = 0, end; begin < inputSections.size(); begin = end) {
    end = inputSections.size();
    scanRelocationsIn(ArrayRef(inputSections).slice(begin));
  }

  in.unwindInfo->prepare();
}

static void addNonWeakDefinition(const Defined *defined) {
  if (config->emitChainedFixups)
    in.chainedFixups->setHasNonWeakDefinition();
  else
    in.weakBinding->addNonWeakDefinition(defined);
}

void Writer::scanSymbols() {
  TimeTraceScope timeScope("Scan symbols");
  ObjCSelRefsHelper::initialize();
  for (Symbol *sym : symtab->getSymbols()) {
    if (auto *defined = dyn_cast<Defined>(sym)) {
      if (!defined->isLive())
        continue;
      if (defined->overridesWeakDef)
        addNonWeakDefinition(defined);
    } else if (const auto *dysym = dyn_cast<DylibSymbol>(sym)) {
      // This branch intentionally doesn't check isLive().
      if (dysym->isDynamicLookup())
        continue;
      dysym->getFile()->refState =
          std::max(dysym->getFile()->refState, dysym->getRefState());
    } else if (isa<Undefined>(sym)) {
      if (ObjCStubsSection::isObjCStubSymbol(sym)) {
        // When -dead_strip is enabled, we don't want to emit any dead stubs.
        // Although this stub symbol is yet undefined, addSym() was called
        // during MarkLive.
        if (config->deadStrip) {
          if (!sym->isLive())
            continue;
        }
        in.objcStubs->addEntry(sym);
      }
    }
  }
}

void Writer::collectFixedVMLibraries() {
  if (!target->isNeXTStatic())
    return;

  auto collect = [&](const FixedVMLibraryInfo &inputInfo) {
    FixedVMLibraryInfo info = inputInfo;
    auto existing = llvm::find_if(fixedVMLibraries, [&](const auto &library) {
      return library.name == info.name;
    });
    if (existing == fixedVMLibraries.end()) {
      fixedVMLibraries.push_back(std::move(info));
      return;
    }

    if (existing->minorVersion != info.minorVersion ||
        existing->headerAddress != info.headerAddress)
      fatal("conflicting LC_LOADFVMLIB metadata for " + info.name);
    existing->reservations.insert(existing->reservations.end(),
                                  info.reservations.begin(),
                                  info.reservations.end());
  };

  for (InputFile *file : inputFiles) {
    if (auto *fvmlibFile = dyn_cast<FVMLibFile>(file))
      collect(fvmlibFile->libraryInfo);
    else if (auto *objFile = dyn_cast<ObjFile>(file))
      for (const FixedVMLibraryInfo &inputInfo : objFile->fixedVMLibraries)
        collect(inputInfo);
  }

  for (FixedVMLibraryInfo &library : fixedVMLibraries) {
    // Multiple loaded objects can describe different reservation segments for
    // the same library, or repeat the same segment. Merge and deduplicate them
    // before checking that the combined ranges do not overlap.
    llvm::sort(library.reservations, [](const FixedVMReservation &a,
                                       const FixedVMReservation &b) {
      return std::tie(a.vmaddr, a.vmsize) < std::tie(b.vmaddr, b.vmsize);
    });
    library.reservations.erase(
        std::unique(library.reservations.begin(), library.reservations.end()),
        library.reservations.end());

    for (size_t i = 1; i < library.reservations.size(); ++i) {
      const FixedVMReservation &previous = library.reservations[i - 1];
      const FixedVMReservation &current = library.reservations[i];
      uint64_t previousEnd = uint64_t(previous.vmaddr) + previous.vmsize;
      if (current.vmaddr < previousEnd)
        fatal("overlapping SG_FVMLIB reservations for " + library.name);
    }
  }

  for (size_t i = 0; i < fixedVMLibraries.size(); ++i) {
    const FixedVMLibraryInfo &a = fixedVMLibraries[i];
    for (size_t j = i + 1; j < fixedVMLibraries.size(); ++j) {
      const FixedVMLibraryInfo &b = fixedVMLibraries[j];
      for (const FixedVMReservation &aReservation : a.reservations) {
        uint64_t aEnd = uint64_t(aReservation.vmaddr) + aReservation.vmsize;
        for (const FixedVMReservation &bReservation : b.reservations) {
          uint64_t bEnd = uint64_t(bReservation.vmaddr) + bReservation.vmsize;
          if (aReservation.vmaddr < bEnd && bReservation.vmaddr < aEnd)
            fatal("fixed-VM libraries " + a.name + " and " + b.name +
                  " reserve overlapping VM ranges");
        }
      }
    }
  }
}

void Writer::validateFixedVMReservations() {
  if (!target->isNeXTStatic())
    return;

  for (const FixedVMLibraryInfo &library : fixedVMLibraries) {
    for (const FixedVMReservation &reservation : library.reservations) {
      uint64_t reservationEnd =
          uint64_t(reservation.vmaddr) + reservation.vmsize;
      for (const OutputSegment *segment : outputSegments) {
        uint64_t segmentEnd = segment->addr + segment->vmSize;
        if (reservation.vmaddr < segmentEnd && segment->addr < reservationEnd)
          fatal("fixed-VM library " + library.name + " reservation [0x" +
                utohexstr(reservation.vmaddr) + ", 0x" +
                utohexstr(reservationEnd) + ") overlaps executable segment " +
                segment->name);
      }
    }
  }
}

// TODO: ld64 enforces the old load commands in a few other cases.
static bool useLCBuildVersion(const PlatformInfo &platformInfo) {
  static const std::array<std::pair<PlatformType, VersionTuple>, 7> minVersion =
      {{{PLATFORM_MACOS, VersionTuple(10, 14)},
        {PLATFORM_IOS, VersionTuple(12, 0)},
        {PLATFORM_IOSSIMULATOR, VersionTuple(13, 0)},
        {PLATFORM_TVOS, VersionTuple(12, 0)},
        {PLATFORM_TVOSSIMULATOR, VersionTuple(13, 0)},
        {PLATFORM_WATCHOS, VersionTuple(5, 0)},
        {PLATFORM_WATCHOSSIMULATOR, VersionTuple(6, 0)}}};
  auto it = llvm::find_if(minVersion, [&](const auto &p) {
    return p.first == platformInfo.target.Platform;
  });
  return it == minVersion.end()
             ? true
             : platformInfo.target.MinDeployment >= it->second;
}

template <class LP> void Writer::createLoadCommands() {
  if (target->isNeXTStatic() && config->outputType == MH_OBJECT) {
    in.header->addLoadCommand(make<LCObjectSegment<LP>>(outputSegments));
    in.header->addLoadCommand(
        make<LCSymtab<LP>>(symtabSection, stringTableSection));
    return;
  }

  uint8_t segIndex = 0;
  for (OutputSegment *seg : outputSegments) {
    in.header->addLoadCommand(make<LCSegment<LP>>(seg->name, seg));
    seg->index = segIndex++;
  }

  // NeXTSTEP's M68k executable format predates dyld and LC_MAIN. Keep its
  // command set to segments, the static symbol table, and the initial thread
  // state consumed by the historical loader.
  if (target->isNeXTStatic()) {
    collectFixedVMLibraries();
    if (config->outputType == MH_PRELOAD) {
      if (!fixedVMLibraries.empty())
        error("M68k NeXTSTEP -preload does not support fixed-VM library "
              "dependencies");
    } else {
      for (const FixedVMLibraryInfo &library : fixedVMLibraries)
        in.header->addLoadCommand(make<LCLoadFVMLib>(library));
    }
    in.header->addLoadCommand(
        make<LCSymtab<LP>>(symtabSection, stringTableSection));
    in.header->addLoadCommand(make<LCUnixThread>());
    return;
  }

  if (config->emitChainedFixups) {
    in.header->addLoadCommand(make<LCChainedFixups>(in.chainedFixups));
    in.header->addLoadCommand(make<LCExportsTrie>(in.exports));
  } else {
    in.header->addLoadCommand(make<LCDyldInfo>(
        in.rebase, in.binding, in.weakBinding, in.lazyBinding, in.exports));
  }
  in.header->addLoadCommand(
      make<LCSymtab<LP>>(symtabSection, stringTableSection));
  in.header->addLoadCommand(
      make<LCDysymtab>(symtabSection, indirectSymtabSection));
  if (!config->umbrella.empty())
    in.header->addLoadCommand(make<LCSubFramework>(config->umbrella));
  if (config->emitEncryptionInfo)
    in.header->addLoadCommand(make<LCEncryptionInfo<LP>>());
  for (StringRef path : config->runtimePaths)
    in.header->addLoadCommand(make<LCRPath>(path));

  switch (config->outputType) {
  case MH_OBJECT:
    break;
  case MH_EXECUTE:
    in.header->addLoadCommand(make<LCLoadDylinker>());
    break;
  case MH_DYLIB:
    in.header->addLoadCommand(make<LCDylib>(LC_ID_DYLIB, config->installName,
                                            config->dylibCompatibilityVersion,
                                            config->dylibCurrentVersion));
    for (StringRef client : config->allowableClients)
      in.header->addLoadCommand(make<LCSubClient>(client));
    break;
  case MH_BUNDLE:
    break;
  case MH_PRELOAD:
    break;
  default:
    llvm_unreachable("unhandled output file type");
  }

  if (config->generateUuid) {
    uuidCommand = make<LCUuid>();
    in.header->addLoadCommand(uuidCommand);
  }

  if (useLCBuildVersion(config->platformInfo))
    in.header->addLoadCommand(make<LCBuildVersion>(config->platformInfo));
  else
    in.header->addLoadCommand(make<LCMinVersion>(config->platformInfo));

  if (config->secondaryPlatformInfo) {
    in.header->addLoadCommand(
        make<LCBuildVersion>(*config->secondaryPlatformInfo));
  }

  // This is down here to match ld64's load command order.
  if (config->outputType == MH_EXECUTE)
    in.header->addLoadCommand(make<LCMain>());

  // See ld64's OutputFile::buildDylibOrdinalMapping for the corresponding
  // library ordinal computation code in ld64.
  int64_t dylibOrdinal = 1;
  DenseMap<StringRef, int64_t> ordinalForInstallName;

  std::vector<DylibFile *> dylibFiles;
  for (InputFile *file : inputFiles) {
    if (auto *dylibFile = dyn_cast<DylibFile>(file))
      dylibFiles.push_back(dylibFile);
  }
  for (size_t i = 0; i < dylibFiles.size(); ++i)
    dylibFiles.insert(dylibFiles.end(), dylibFiles[i]->extraDylibs.begin(),
                      dylibFiles[i]->extraDylibs.end());

  for (DylibFile *dylibFile : dylibFiles) {
    if (dylibFile->isBundleLoader) {
      dylibFile->ordinal = BIND_SPECIAL_DYLIB_MAIN_EXECUTABLE;
      // Shortcut since bundle-loader does not re-export the symbols.

      dylibFile->reexport = false;
      continue;
    }

    // Don't emit load commands for a dylib that is not referenced if:
    // - it was added implicitly (via a reexport, an LC_LOAD_DYLINKER --
    //   if it's on the linker command line, it's explicit)
    // - or it's marked MH_DEAD_STRIPPABLE_DYLIB
    // - or the flag -dead_strip_dylibs is used
    // FIXME: `isReferenced()` is currently computed before dead code
    // stripping, so references from dead code keep a dylib alive. This
    // matches ld64, but it's something we should do better.
    if (!dylibFile->isReferenced() && !dylibFile->forceNeeded &&
        (!dylibFile->isExplicitlyLinked() || dylibFile->deadStrippable ||
         config->deadStripDylibs))
      continue;

    // Several DylibFiles can have the same installName. Only emit a single
    // load command for that installName and give all these DylibFiles the
    // same ordinal.
    // This can happen in several cases:
    // - a new framework could change its installName to an older
    //   framework name via an $ld$ symbol depending on platform_version
    // - symlinks (for example, libpthread.tbd is a symlink to libSystem.tbd;
    //   Foo.framework/Foo.tbd is usually a symlink to
    //   Foo.framework/Versions/Current/Foo.tbd, where
    //   Foo.framework/Versions/Current is usually a symlink to
    //   Foo.framework/Versions/A)
    // - a framework can be linked both explicitly on the linker
    //   command line and implicitly as a reexport from a different
    //   framework. The re-export will usually point to the tbd file
    //   in Foo.framework/Versions/A/Foo.tbd, while the explicit link will
    //   usually find Foo.framework/Foo.tbd. These are usually symlinks,
    //   but in a --reproduce archive they will be identical but distinct
    //   files.
    // In the first case, *semantically distinct* DylibFiles will have the
    // same installName.
    int64_t &ordinal = ordinalForInstallName[dylibFile->installName];
    if (ordinal) {
      dylibFile->ordinal = ordinal;
      continue;
    }

    ordinal = dylibFile->ordinal = dylibOrdinal++;
    LoadCommandType lcType = LC_LOAD_DYLIB;
    if (dylibFile->reexport) {
      if (dylibFile->forceWeakImport)
        warn(path::filename(dylibFile->getName()) +
             " is re-exported so cannot be weak-linked");

      lcType = LC_REEXPORT_DYLIB;
    } else if (dylibFile->forceWeakImport ||
               dylibFile->refState == RefState::Weak) {
      lcType = LC_LOAD_WEAK_DYLIB;
    }
    in.header->addLoadCommand(make<LCDylib>(lcType, dylibFile->installName,
                                            dylibFile->compatibilityVersion,
                                            dylibFile->currentVersion));
  }

  for (const auto &dyldEnv : config->dyldEnvs)
    in.header->addLoadCommand(make<LCDyldEnv>(dyldEnv));

  if (functionStartsSection)
    in.header->addLoadCommand(make<LCFunctionStarts>(functionStartsSection));
  if (dataInCodeSection)
    in.header->addLoadCommand(make<LCDataInCode>(dataInCodeSection));
  if (codeSignatureSection)
    in.header->addLoadCommand(make<LCCodeSignature>(codeSignatureSection));

  const uint32_t MACOS_MAXPATHLEN = 1024;
  config->headerPad = std::max(
      config->headerPad, (config->headerPadMaxInstallNames
                              ? LCDylib::getInstanceCount() * MACOS_MAXPATHLEN
                              : 0));
}

// __objc_stubs is synthetic, so the input section sorting in
// sortSegmentsAndSections() does not reach its entries. Order each stub by the
// priority of the earliest-laid-out section that calls it, which keeps the
// stubs reached during startup together.
static void orderObjCStubsByCallerPriority(
    const DenseMap<const InputSection *, int> &priorities) {
  if (priorities.empty() || !in.objcStubs->isNeeded())
    return;

  // ICF may make the prioritized section differ from the section whose
  // relocations describe the original calls. Use the canonical section for
  // priority lookup, but scan the original section's relocations.
  DenseMap<const Symbol *, int> stubPriority;
  for (const ConcatInputSection *isec : inputSections) {
    if (!isCodeSection(*isec))
      continue;
    const auto *priorityIsec = cast<ConcatInputSection>(isec->canonical());
    if (priorityIsec->shouldOmitFromOutput())
      continue;
    auto prio = priorities.find(priorityIsec);
    if (prio == priorities.end())
      continue;
    for (const Relocation &r : isec->relocs) {
      if (!target->hasAttr(r.type, RelocAttrBits::BRANCH))
        continue;
      auto *stub = dyn_cast_if_present<Symbol *>(r.referent);
      if (!stub || !ObjCStubsSection::isObjCStubSymbol(stub))
        continue;
      auto [it, inserted] = stubPriority.try_emplace(stub, prio->second);
      if (!inserted)
        it->second = std::min(it->second, prio->second);
    }
  }
  if (stubPriority.empty())
    return;

  in.objcStubs->sortSymbols(stubPriority);
}

// Sorting only can happen once all outputs have been collected. Here we sort
// segments, output sections within each segment, and input sections within each
// output segment.
static void sortSegmentsAndSections() {
  TimeTraceScope timeScope("Sort segments and sections");
  sortOutputSegments();

  DenseMap<const InputSection *, int> isecPriorities =
      priorityBuilder.buildInputSectionPriorities();

  orderObjCStubsByCallerPriority(isecPriorities);

  uint32_t sectionIndex = 0;
  for (OutputSegment *seg : outputSegments) {
    seg->sortOutputSections();
    // References from thread-local variable sections are treated as offsets
    // relative to the start of the thread-local data memory area, which
    // is initialized via copying all the TLV data sections (which are all
    // contiguous). If later data sections require a greater alignment than
    // earlier ones, the offsets of data within those sections won't be
    // guaranteed to aligned unless we normalize alignments. We therefore use
    // the largest alignment for all TLV data sections.
    uint32_t tlvAlign = 0;
    for (const OutputSection *osec : seg->getSections())
      if (isThreadLocalData(osec->flags) && osec->align > tlvAlign)
        tlvAlign = osec->align;

    for (OutputSection *osec : seg->getSections()) {
      // Now that the output sections are sorted, assign the final
      // output section indices.
      if (!osec->isHidden())
        osec->index = ++sectionIndex;
      if (isThreadLocalData(osec->flags)) {
        if (!firstTLVDataSection)
          firstTLVDataSection = osec;
        osec->align = tlvAlign;
      }

      if (auto *merged = dyn_cast<ConcatOutputSection>(osec)) {
        auto coldIt = std::stable_partition(
            merged->inputs.begin(), merged->inputs.end(),
            [](InputSection *isec) { return !isec->isCold; });
        if (!isecPriorities.empty()) {
          std::stable_sort(merged->inputs.begin(), coldIt,
                           [&](InputSection *a, InputSection *b) {
                             return isecPriorities.lookup(a) <
                                    isecPriorities.lookup(b);
                           });
        }
      }
    }
  }
}

template <class LP> void Writer::createOutputSections() {
  TimeTraceScope timeScope("Create output sections");
  // First, create hidden sections
  stringTableSection = make<StringTableSection>();
  symtabSection = makeSymtabSection<LP>(*stringTableSection);
  indirectSymtabSection = make<IndirectSymtabSection>();
  if (config->adhocCodesign)
    codeSignatureSection = make<CodeSignatureSection>();
  if (config->emitDataInCodeInfo)
    dataInCodeSection = make<DataInCodeSection>();
  if (config->emitFunctionStarts)
    functionStartsSection = make<FunctionStartsSection>();

  switch (config->outputType) {
  case MH_OBJECT:
    break;
  case MH_EXECUTE:
    make<PageZeroSection>();
    break;
  case MH_PRELOAD:
  case MH_DYLIB:
  case MH_BUNDLE:
    break;
  default:
    llvm_unreachable("unhandled output file type");
  }

  // Then add input sections to output sections.
  for (ConcatInputSection *isec : inputSections) {
    if (isec->shouldOmitFromOutput())
      continue;
    ConcatOutputSection *osec = cast<ConcatOutputSection>(isec->parent);
    osec->addInput(isec);
    osec->inputOrder =
        std::min(osec->inputOrder, static_cast<int>(isec->outSecOff));
  }

  // Once all the inputs are added, we can finalize the output section
  // properties and create the corresponding output segments.
  for (const auto &it : concatOutputSections) {
    StringRef segname = it.first.first;
    ConcatOutputSection *osec = it.second;
    assert(segname != segment_names::ld);
    if (osec->isNeeded()) {
      // See comment in ObjFile::splitEhFrames()
      if (osec->name == section_names::ehFrame &&
          segname == segment_names::text)
        osec->align = target->wordSize;

      // MC keeps the default 1-byte alignment for __thread_vars, even though it
      // contains pointers that are fixed up by dyld, which requires proper
      // alignment.
      if (isThreadLocalVariables(osec->flags))
        osec->align = std::max<uint32_t>(osec->align, target->wordSize);

      getOrCreateOutputSegment(segname)->addOutputSection(osec);
    }
  }

  for (SyntheticSection *ssec : syntheticSections) {
    if (config->outputType == MH_OBJECT)
      continue;
    // A NeXT preload keeps its Mach-O header at file offset zero, outside all
    // loadable segments. writeSections() emits it separately below.
    if (config->outputType == MH_PRELOAD && ssec == in.header)
      continue;
    auto it = concatOutputSections.find({ssec->segname, ssec->name});
    // We add all LinkEdit sections here because we don't know if they are
    // needed until their finalizeContents() methods get called later. While
    // this means that we add some redundant sections to __LINKEDIT, there is
    // is no redundancy in the output, as we do not emit section headers for
    // any LinkEdit sections.
    if (ssec->isNeeded() || ssec->segname == segment_names::linkEdit) {
      if (it == concatOutputSections.end()) {
        getOrCreateOutputSegment(ssec->segname)->addOutputSection(ssec);
      } else {
        fatal("section from " +
              toString(it->second->firstSection()->getFile()) +
              " conflicts with synthetic section " + ssec->segname + "," +
              ssec->name);
      }
    }
  }

  // The NeXT boot loader treats the first two segment payloads as one
  // contiguous image. Keep an empty __DATA segment in the second slot when
  // the input has no data or BSS sections.
  if (config->outputType == MH_PRELOAD)
    getOrCreateOutputSegment(segment_names::data);

  // dyld requires __LINKEDIT segment to always exist (even if empty).
  if (config->outputType != MH_OBJECT)
    linkEditSegment = getOrCreateOutputSegment(segment_names::linkEdit);
}

void Writer::finalizeAddresses() {
  TimeTraceScope timeScope("Finalize addresses");
  uint64_t pageSize = target->getPageSize();
  const bool isPreload = config->outputType == MH_PRELOAD;
  const bool isRelocatable = config->outputType == MH_OBJECT;
  const uint64_t segmentAlignment = isPreload       ? config->segmentAlignment
                                    : isRelocatable ? 1
                                                    : pageSize;
  constexpr uint64_t addressSpaceSize = uint64_t{1} << 32;

  auto alignPreloadValue = [&](uint64_t value, uint64_t alignment,
                               StringRef description) {
    if (value > addressSpaceSize - (alignment - 1)) {
      error("M68k NeXTSTEP -preload " + description +
            " overflows 32-bit address space");
      return value;
    }
    return alignToPowerOf2(value, alignment);
  };

  if (isPreload) {
    // The NeXT boot loader consumes exactly the first two LC_SEGMENT payloads
    // as one image. Keep the supported layout explicit instead of silently
    // putting a segment such as __DATA_CONST between __TEXT and __DATA.
    if (outputSegments.size() < 2 ||
        outputSegments[0]->name != segment_names::text ||
        outputSegments[1]->name != segment_names::data)
      error("M68k NeXTSTEP -preload requires __TEXT and __DATA as its first "
            "two segments");
    for (OutputSegment *seg : outputSegments)
      if (seg->name != segment_names::text &&
          seg->name != segment_names::data &&
          seg->name != segment_names::linkEdit)
        error("M68k NeXTSTEP -preload does not support payload segment " +
              seg->name);

    for (const auto &entry : config->segmentAddresses) {
      auto it = llvm::find_if(outputSegments, [&](const OutputSegment *seg) {
        return seg->name == entry.first;
      });
      if (it == outputSegments.end())
        error("-segaddr names a segment that is not present: " + entry.first);
      if ((entry.second & (segmentAlignment - 1)) != 0)
        error("-segaddr " + entry.first + " address 0x" +
              Twine::utohexstr(entry.second) +
              " is not aligned to -segalign 0x" +
              Twine::utohexstr(segmentAlignment));
    }
    // Legacy ld starts the first payload immediately after the external
    // header and load commands (including headerpad). Segment alignment is
    // applied to payload sizes below, not to this initial file offset.
    fileOff = in.header->getSize();
  } else if (isRelocatable) {
    // MH_OBJECT has no page-mapped image. Section addresses and file offsets
    // are laid out with only their declared section alignments.
    fileOff = in.header->getSize();
    if (target->isNeXTStatic())
      objectFileOffBase = fileOff;
  }
  // We could parallelize this loop, but local benchmarking indicates it is
  // faster to do it all in the main thread.
  for (OutputSegment *seg : outputSegments) {
    if (seg == linkEditSegment)
      continue;
    for (OutputSection *osec : seg->getSections()) {
      if (!osec->isNeeded())
        continue;
      // Other kinds of OutputSections have already been finalized.
      if (auto *concatOsec = dyn_cast<ConcatOutputSection>(osec))
        concatOsec->finalizeContents();
    }
  }

  // Ensure that segments (and the sections they contain) are allocated
  // addresses in ascending order, which dyld requires.
  //
  // Note that at this point, __LINKEDIT sections are empty, but we need to
  // determine addresses of other segments/sections before generating its
  // contents.
  for (OutputSegment *seg : outputSegments) {
    if (seg == linkEditSegment)
      continue;
    if (isPreload) {
      uint64_t nextAddress =
          alignPreloadValue(addr, segmentAlignment, "segment start");
      auto fixedAddress = config->segmentAddresses.find(seg->name);
      if (fixedAddress != config->segmentAddresses.end()) {
        if (fixedAddress->second < nextAddress) {
          error("-segaddr " + seg->name + " overlaps the preceding segment");
        } else if (seg->name == segment_names::data &&
                   fixedAddress->second != nextAddress) {
          error("M68k NeXTSTEP -preload requires __DATA to immediately follow "
                "__TEXT");
        }
        nextAddress = fixedAddress->second;
      }
      addr = nextAddress;
    }
    seg->addr = addr;
    const uint64_t segmentStart = addr;
    assignAddresses(seg);
    // codesign / libstuff checks for segment ordering by verifying that
    // `fileOff + fileSize == next segment fileOff`. So we call
    // alignToPowerOf2() before (instead of after) computing fileSize to ensure
    // that the segments are contiguous. We handle addr / vmSize similarly for
    // the same reason.
    if (isPreload) {
      const uint64_t payloadSize = alignPreloadValue(
          fileOff - seg->fileOff, segmentAlignment, "segment file size");
      if (seg->fileOff > addressSpaceSize - payloadSize)
        error("M68k NeXTSTEP -preload segment file extent overflows 32-bit "
              "output");
      else
        fileOff = seg->fileOff + payloadSize;
      addr = alignPreloadValue(addr, segmentAlignment, "segment size");
    } else if (!isRelocatable) {
      fileOff = alignToPowerOf2(fileOff, pageSize);
      addr = alignToPowerOf2(addr, pageSize);
    }
    seg->vmSize = addr - seg->addr;
    seg->fileSize = fileOff - seg->fileOff;
    if (isPreload && (seg->addr > std::numeric_limits<uint32_t>::max() ||
                      seg->vmSize > std::numeric_limits<uint32_t>::max() ||
                      seg->fileSize > std::numeric_limits<uint32_t>::max() ||
                      seg->fileOff > std::numeric_limits<uint32_t>::max()))
      error("M68k NeXTSTEP -preload segment " + seg->name +
            " exceeds 32-bit Mach-O segment limits");

    if (isPreload && seg->name == segment_names::text) {
      OutputSection *textSection = nullptr;
      for (OutputSection *osec : seg->getSections())
        if (osec->name == section_names::text) {
          textSection = osec;
          break;
        }
      if (!textSection || !textSection->getSize()) {
        error(
            "M68k NeXTSTEP -preload requires a nonempty __TEXT,__text section");
      } else {
        config->preloadEntry = textSection->addr;
        if (config->preloadEntry != segmentStart)
          error("-segaddr __TEXT must place the first instruction at the "
                "requested address");
      }
      if (seg->vmSize != seg->fileSize)
        error(
            "M68k NeXTSTEP -preload requires __TEXT vmsize to equal filesize");
    }
    seg->assignAddressesToStartEndSymbols();
  }

  // Relocation-table attributes are meaningful only in MH_OBJECT files. A
  // NeXT final link consumes the relocations, including those preserved by a
  // preceding -r, so do not carry those input-only bits into the image.
  if (target->isNeXTStatic() && !isRelocatable)
    for (OutputSegment *seg : outputSegments)
      for (OutputSection *osec : seg->getSections())
        if (isa<ConcatOutputSection>(osec))
          osec->flags &= ~(S_ATTR_EXT_RELOC | S_ATTR_LOC_RELOC);
}

void Writer::validateRelocatableInput() {
  std::map<NamePair, uint32_t> sectionAttributes;
  std::map<NamePair, uint8_t> sectionTypes;
  for (InputFile *file : inputFiles) {
    // Archive containers and their not-yet-extracted members are not link
    // inputs. Validate the concrete files that archive resolution selected.
    if (isa<ArchiveFile>(file) || file->lazy)
      continue;
    auto *objFile = dyn_cast<ObjFile>(file);
    if (!objFile) {
      error("M68k NeXTSTEP -r accepts only Mach-O object files; " +
            toString(file) + " is unsupported");
      continue;
    }
    if (objFile->builtFromBitcode)
      error(toString(objFile) + ": M68k NeXTSTEP -r does not support bitcode");
    if (!objFile->fixedVMLibraries.empty())
      error(toString(objFile) +
            ": M68k NeXTSTEP -r does not support fixed-VM library metadata");
    if (!objFile->getDataInCode().empty())
      error(toString(objFile) +
            ": M68k NeXTSTEP -r does not support data-in-code metadata");
    if (!objFile->getOptimizationHints().empty())
      error(toString(objFile) +
            ": M68k NeXTSTEP -r does not support linker optimization hints");

    for (const Section *section : objFile->sections) {
      if (section->segname != segment_names::text &&
          section->segname != segment_names::data &&
          section->segname != segment_names::objc &&
          section->segname != segment_names::dwarf)
        error(toString(objFile) +
              ": M68k NeXTSTEP -r does not support section " +
              section->segname + "," + section->name);

      uint8_t type = sectionType(section->flags);
      if (type != S_REGULAR &&
          !(section->segname == segment_names::data && type == S_ZEROFILL) &&
          !(section->segname == segment_names::text &&
            (type == S_CSTRING_LITERALS || type == S_4BYTE_LITERALS ||
             type == S_8BYTE_LITERALS || type == S_16BYTE_LITERALS)))
        error(toString(objFile) +
              ": M68k NeXTSTEP -r does not support section " +
              section->segname + "," + section->name + " of type " +
              Twine(static_cast<unsigned>(type)));

      uint32_t attributes = section->flags & SECTION_ATTRIBUTES;
      attributes &= ~(S_ATTR_EXT_RELOC | S_ATTR_LOC_RELOC);
      constexpr uint32_t supportedAttributes = S_ATTR_PURE_INSTRUCTIONS |
                                               S_ATTR_NO_DEAD_STRIP |
                                               S_ATTR_SOME_INSTRUCTIONS |
                                               S_ATTR_DEBUG;
      if (attributes & ~supportedAttributes)
        error(toString(objFile) +
              ": M68k NeXTSTEP -r does not support section " +
              section->segname + "," + section->name + " attributes 0x" +
              Twine::utohexstr(attributes & ~supportedAttributes));

      if ((attributes & S_ATTR_DEBUG) &&
          section->segname != segment_names::dwarf)
        error(toString(objFile) +
              ": M68k NeXTSTEP -r only supports S_ATTR_DEBUG in __DWARF");

      NamePair name{section->segname, section->name};
      auto [typeIt, insertedType] = sectionTypes.try_emplace(name, type);
      if (!insertedType && typeIt->second != type)
        error(toString(objFile) + ": M68k NeXTSTEP -r cannot combine section " +
              section->segname + "," + section->name +
              " with inconsistent section types");

      auto [it, inserted] = sectionAttributes.try_emplace(name, attributes);
      uint32_t safelyMergeableAttributes =
          S_ATTR_SOME_INSTRUCTIONS | S_ATTR_NO_DEAD_STRIP;
      // Older LLVM M68k objects can mark __text PURE while current NeXT MC
      // leaves it unspecified. NeXT output drops both instruction bits, so a
      // mixed partial link need not assert that all its bytes are code. Keep
      // mismatches in other sections and attributes on the strict path.
      if (target->isNeXTStatic() && type == S_REGULAR &&
          section->segname == segment_names::text &&
          section->name == section_names::text)
        safelyMergeableAttributes |= S_ATTR_PURE_INSTRUCTIONS;
      if (!inserted &&
          ((it->second ^ attributes) & ~safelyMergeableAttributes))
        error(toString(objFile) + ": M68k NeXTSTEP -r cannot combine section " +
              section->segname + "," + section->name +
              " with inconsistent attributes");
      it->second |= attributes;
    }
  }
}

void Writer::finalizeRelocatableOutput() {
  symtabSection->finalizeContents();
  uint64_t nextFileOff = fileOff;

  for (OutputSegment *seg : outputSegments) {
    for (OutputSection *osec : seg->getSections()) {
      auto *concat = dyn_cast<ConcatOutputSection>(osec);
      if (!concat)
        continue;

      std::vector<relocation_info> &outputRelocs = objectRelocations[osec];
      for (const ConcatInputSection *isec : concat->inputs) {
        for (const Relocation &r : isec->relocs) {
          const uint64_t address = isec->outSecOff + r.offset;
          if (address >
              static_cast<uint64_t>(std::numeric_limits<int32_t>::max())) {
            error("M68k NeXTSTEP -r section relocation offset exceeds 31 bits");
            continue;
          }

          relocation_info outReloc{};
          outReloc.r_address = address;
          outReloc.r_pcrel = r.pcrel;
          outReloc.r_length = r.length;
          outReloc.r_extern = r.isExtern;
          outReloc.r_type = r.type;
          if (r.isExtern) {
            auto *sym = r.referent.dyn_cast<Symbol *>();
            if (!sym || sym->symtabIndex == UINT32_MAX) {
              error("M68k NeXTSTEP -r relocation at " +
                    isec->getLocation(r.offset) +
                    " refers to a symbol omitted from the output symbol table");
              continue;
            }
            if (sym->symtabIndex > 0x00ffffff) {
              error("M68k NeXTSTEP -r symbol index exceeds relocation format "
                    "limit");
              continue;
            }
            outReloc.r_symbolnum = sym->symtabIndex;
          } else if (auto *referentIsec =
                         r.referent.dyn_cast<InputSection *>()) {
            if (!referentIsec->parent || !referentIsec->parent->index) {
              error("M68k NeXTSTEP -r local relocation has no output section");
              continue;
            }
            if (referentIsec->parent->index > 0x00ffffff) {
              error("M68k NeXTSTEP -r section index exceeds relocation format "
                    "limit");
              continue;
            }
            outReloc.r_symbolnum = referentIsec->parent->index;
          } else {
            outReloc.r_symbolnum = R_ABS;
          }
          outputRelocs.push_back(outReloc);
        }
      }

      llvm::stable_sort(outputRelocs,
                        [](const relocation_info &a, const relocation_info &b) {
                          return a.r_address < b.r_address;
                        });
      osec->flags &= ~(S_ATTR_EXT_RELOC | S_ATTR_LOC_RELOC);
      for (const relocation_info &reloc : outputRelocs)
        osec->flags |= reloc.r_extern ? S_ATTR_EXT_RELOC : S_ATTR_LOC_RELOC;
      if (outputRelocs.size() > UINT32_MAX) {
        error("M68k NeXTSTEP -r has too many section relocations");
        continue;
      }
      osec->relocationCount = outputRelocs.size();
      if (!outputRelocs.empty()) {
        nextFileOff = alignTo(nextFileOff, sizeof(uint32_t));
        if (nextFileOff > UINT32_MAX) {
          error("M68k NeXTSTEP -r relocation offset exceeds 32 bits");
          continue;
        }
        osec->relocationFileOff = nextFileOff;
        nextFileOff += outputRelocs.size() * sizeof(relocation_info);
      }
    }
  }

  nextFileOff = alignTo(nextFileOff, target->wordSize);
  if (nextFileOff > UINT32_MAX) {
    error("M68k NeXTSTEP -r symbol table offset exceeds 32 bits");
    return;
  }
  symtabSection->fileOff = nextFileOff;
  nextFileOff += symtabSection->getFileSize();
  nextFileOff = alignTo(nextFileOff, stringTableSection->align);
  if (nextFileOff > UINT32_MAX) {
    error("M68k NeXTSTEP -r string table offset exceeds 32 bits");
    return;
  }
  stringTableSection->fileOff = nextFileOff;
  nextFileOff += stringTableSection->getFileSize();
  if (nextFileOff > UINT32_MAX)
    error("M68k NeXTSTEP -r output exceeds 32-bit Mach-O file limits");
  fileOff = nextFileOff;
}

void Writer::finalizeLinkEditSegment() {
  TimeTraceScope timeScope("Finalize __LINKEDIT segment");
  // Fill __LINKEDIT contents.
  std::array<LinkEditSection *, 10> linkEditSections{
      in.rebase,         in.binding,
      in.weakBinding,    in.lazyBinding,
      in.exports,        in.chainedFixups,
      symtabSection,     indirectSymtabSection,
      dataInCodeSection, functionStartsSection,
  };

  parallelForEach(linkEditSections.begin(), linkEditSections.end(),
                  [](LinkEditSection *osec) {
                    if (osec)
                      osec->finalizeContents();
                  });

  // Now that __LINKEDIT is filled out, do a proper calculation of its
  // addresses and offsets.
  if (config->outputType == MH_PRELOAD) {
    auto fixedAddress = config->segmentAddresses.find(linkEditSegment->name);
    if (fixedAddress != config->segmentAddresses.end()) {
      if (fixedAddress->second < addr)
        error("-segaddr __LINKEDIT overlaps the preceding segment");
      else
        addr = fixedAddress->second;
    }
  }
  linkEditSegment->addr = addr;
  assignAddresses(linkEditSegment);
  // No need to page-align fileOff / addr here since this is the last segment.
  linkEditSegment->vmSize = addr - linkEditSegment->addr;
  linkEditSegment->fileSize = fileOff - linkEditSegment->fileOff;
  if (config->outputType == MH_PRELOAD &&
      (linkEditSegment->addr > std::numeric_limits<uint32_t>::max() ||
       linkEditSegment->vmSize > std::numeric_limits<uint32_t>::max() ||
       linkEditSegment->fileSize > std::numeric_limits<uint32_t>::max() ||
       linkEditSegment->fileOff > std::numeric_limits<uint32_t>::max()))
    error("M68k NeXTSTEP -preload __LINKEDIT exceeds 32-bit Mach-O segment "
          "limits");
  if (config->outputType == MH_PRELOAD)
    linkEditSegment->assignAddressesToStartEndSymbols();
}

void Writer::assignAddresses(OutputSegment *seg) {
  seg->fileOff = fileOff;
  const bool isPreload = config->outputType == MH_PRELOAD;
  const bool isNeXTObject =
      target->isNeXTStatic() && config->outputType == MH_OBJECT;
  constexpr uint64_t addressSpaceSize = uint64_t{1} << 32;

  for (OutputSection *osec : seg->getSections()) {
    if (!osec->isNeeded())
      continue;
    const bool zeroFill = isZeroFill(osec->flags);
    const bool isNeXTObjectZeroFill = isNeXTObject && zeroFill;
    if (isPreload) {
      const uint64_t mask = osec->align - 1;
      if (addr > addressSpaceSize - mask || fileOff > addressSpaceSize - mask) {
        error(
            "M68k NeXTSTEP -preload section alignment overflows 32-bit output");
        return;
      }
    }
    uint64_t sectionFileOff = fileOff;
    if (!isPreload && !isNeXTObjectZeroFill)
      sectionFileOff = alignToPowerOf2(fileOff, osec->align);
    addr = alignToPowerOf2(addr, osec->align);
    if (isNeXTObject && !zeroFill) {
      // The single LC_SEGMENT command for an MH_OBJECT file describes section
      // addresses from zero but spans file offsets after the header. Account
      // for file alignment padding in section addresses too, or independent
      // alignment can make the file extent exceed the virtual extent.
      uint64_t fileOffset = sectionFileOff - objectFileOffBase;
      addr = std::max(addr, alignToPowerOf2(fileOffset, osec->align));
    }
    // M68k NeXTSTEP MH_OBJECT zero-fill sections have no file extent. Their
    // declared alignment applies to their VM address, but must not add
    // hypothetical file padding to either that address or the file cursor.
    osec->addr = addr;
    if (isPreload) {
      // The boot loader copies each segment payload directly to vmaddr.
      // Derive section file offsets from their VM offsets, as legacy ld does,
      // so the copied image retains that mapping even when headerSize is not
      // section-aligned.
      const uint64_t sectionOffset = addr - seg->addr;
      if (seg->fileOff > addressSpaceSize - sectionOffset) {
        error("M68k NeXTSTEP -preload section file offset overflows 32-bit "
              "output");
        return;
      }
      osec->fileOff =
          zeroFill ? 0 : seg->fileOff + sectionOffset;
    } else {
      if (!isNeXTObjectZeroFill)
        fileOff = sectionFileOff;
      osec->fileOff = zeroFill ? 0 : fileOff;
    }
    osec->finalize();
    osec->assignAddressesToStartEndSymbols();

    if (isPreload &&
        (addr > addressSpaceSize || osec->getSize() > addressSpaceSize - addr ||
         osec->fileOff > addressSpaceSize ||
         osec->getFileSize() > addressSpaceSize - osec->fileOff)) {
      error("M68k NeXTSTEP -preload section " + osec->name +
            " exceeds 32-bit output limits");
      return;
    }
    addr += osec->getSize();
    if (isPreload) {
      if (!isZeroFill(osec->flags))
        fileOff = osec->fileOff + osec->getFileSize();
    } else if (!isNeXTObjectZeroFill) {
      fileOff += osec->getFileSize();
    }
  }
}

void Writer::openFile() {
  Expected<std::unique_ptr<FileOutputBuffer>> bufferOrErr =
      FileOutputBuffer::create(
          config->outputFile, fileOff,
          config->outputType == MH_OBJECT ? 0 : FileOutputBuffer::F_executable);

  if (!bufferOrErr)
    fatal("failed to open " + config->outputFile + ": " +
          llvm::toString(bufferOrErr.takeError()));
  buffer = std::move(*bufferOrErr);
  in.bufferStart = buffer->getBufferStart();
}

void Writer::writeSections() {
  TimeTraceScope timeScope("Write output sections");

  uint8_t *buf = buffer->getBufferStart();
  std::vector<const OutputSection *> osecs;
  for (const OutputSegment *seg : outputSegments)
    append_range(osecs, seg->getSections());

  parallelForEach(osecs.begin(), osecs.end(), [&](const OutputSection *osec) {
    osec->writeTo(buf + osec->fileOff);
  });
  if (config->outputType == MH_PRELOAD || config->outputType == MH_OBJECT)
    in.header->writeTo(buf);
  if (config->outputType == MH_OBJECT) {
    for (const auto &entry : objectRelocations) {
      const OutputSection *osec = entry.first;
      uint8_t *relocBuf = buf + osec->relocationFileOff;
      for (const relocation_info &reloc : entry.second) {
        target->writeRelocationInfo(relocBuf, reloc);
        relocBuf += sizeof(relocation_info);
      }
    }
    symtabSection->writeTo(buf + symtabSection->fileOff);
    stringTableSection->writeTo(buf + stringTableSection->fileOff);
  }
}

void Writer::applyOptimizationHints() {
  if (!is_contained({AK_arm64, AK_arm64e, AK_arm64_32}, config->arch()) ||
      config->ignoreOptimizationHints)
    return;

  uint8_t *buf = buffer->getBufferStart();
  TimeTraceScope timeScope("Apply linker optimization hints");
  parallelForEachFineGrained(inputFiles, [buf](const InputFile *file) {
    if (const auto *objFile = dyn_cast<ObjFile>(file))
      macho::applyOptimizationHints(buf, *objFile);
  });
}

// In order to utilize multiple cores, we first split the buffer into chunks,
// compute a hash for each chunk, and then compute a hash value of the hash
// values.
void Writer::writeUuid() {
  TimeTraceScope timeScope("Computing UUID");

  ArrayRef<uint8_t> data{buffer->getBufferStart(), buffer->getBufferEnd()};
  std::vector<ArrayRef<uint8_t>> chunks = split(data, 1024 * 1024);

  // Leave one slot for filename
  std::vector<uint64_t> hashes(chunks.size() + 1);
  parallelFor(0, chunks.size(),
              [&](size_t i) { hashes[i] = xxh3_64bits(chunks[i]); });
  // Append the output filename so that identical binaries with different names
  // don't get the same UUID.
  hashes[chunks.size()] = xxh3_64bits(sys::path::filename(config->finalOutput));

  uint64_t digest = xxh3_64bits({reinterpret_cast<uint8_t *>(hashes.data()),
                                 hashes.size() * sizeof(uint64_t)});
  uuidCommand->writeUuid(digest);
}

// This is step 5 of the algorithm described in the class comment of
// ChainedFixupsSection.
void Writer::buildFixupChains() {
  if (!config->emitChainedFixups)
    return;

  const std::vector<Location> &loc = in.chainedFixups->getLocations();
  if (loc.empty())
    return;

  TimeTraceScope timeScope("Build fixup chains");

  const uint64_t pageSize = target->getPageSize();

  for (size_t i = 0, count = loc.size(); i < count;) {
    const OutputSegment *oseg = loc[i].isec->parent->parent;
    uint8_t *buf = buffer->getBufferStart() + oseg->fileOff;
    uint64_t pageIdx = loc[i].offset / pageSize;
    ++i;

    while (i < count && loc[i].isec->parent->parent == oseg &&
           (loc[i].offset / pageSize) == pageIdx) {
      uint64_t offset = loc[i].offset - loc[i - 1].offset;
      if (offset < target->wordSize) {
        error(loc[i].isec->getSegName() + "," + loc[i].isec->getName() +
              ", offset " +
              Twine(loc[i].offset - loc[i].isec->parent->getSegmentOffset()) +
              ": fixups overlap");
        return;
      }

      // The "next" field is in the same location for bind and rebase entries.
      uint8_t *prev = buf + loc[i - 1].offset;
      if (config->arch() == AK_arm64e) {
        auto *entry =
            reinterpret_cast<dyld_chained_ptr_arm64e_auth_bind *>(prev);
        entry->next = offset / ChainedFixupsSection::chainStride();
      } else {
        // These fixups may be only 4-byte aligned.
        dyld_chained_ptr_64_bind entry;
        memcpy(&entry, prev, sizeof(entry));
        entry.next = offset / ChainedFixupsSection::chainStride();
        memcpy(prev, &entry, sizeof(entry));
      }
      ++i;
    }
  }
}

void Writer::writeCodeSignature() {
  if (codeSignatureSection) {
    TimeTraceScope timeScope("Write code signature");
    codeSignatureSection->writeHashes(buffer->getBufferStart());
  }
}

void Writer::writeOutputFile() {
  TimeTraceScope timeScope("Write output file");
  if (config->outputType == MH_PRELOAD && errorCount())
    return;
  openFile();
  if (config->outputType != MH_OBJECT)
    reportPendingUndefinedSymbols();
  if (errorCount())
    return;
  writeSections();
  applyOptimizationHints();
  buildFixupChains();
  if (config->generateUuid)
    writeUuid();
  writeCodeSignature();

  if (auto e = buffer->commit())
    fatal("failed to write output '" + buffer->getPath() +
          "': " + toString(std::move(e)));
}

template <class LP> void Writer::run() {
  const bool isRelocatable = config->outputType == MH_OBJECT;
  if (isRelocatable)
    validateRelocatableInput();
  else
    treatSpecialUndefineds();
  if (!isRelocatable && config->entry && needsBinding(config->entry))
    in.stubs->addEntry(config->entry);

  // Canonicalization of all pointers to InputSections should be handled by
  // these two scan* methods. I.e. from this point onward, for all live
  // InputSections, we should have `isec->canonical() == isec`.
  if (!isRelocatable)
    scanSymbols();
  if (in.objcStubs->isNeeded())
    in.objcStubs->setUp();
  if (in.objcMethList->isNeeded())
    in.objcMethList->setUp();
  scanRelocations();
  if (!isRelocatable && in.initOffsets->isNeeded())
    in.initOffsets->setUp();

  // Do not proceed if there were undefined or duplicate symbols.
  if (!isRelocatable)
    reportPendingUndefinedSymbols();
  reportPendingDuplicateSymbols();
  if (errorCount())
    return;

  if (!isRelocatable && in.stubHelper && in.stubHelper->isNeeded())
    in.stubHelper->setUp();

  if (!isRelocatable && in.objCImageInfo->isNeeded())
    in.objCImageInfo->finalizeContents();

  // At this point, we should know exactly which output sections are needed,
  // courtesy of scanSymbols() and scanRelocations().
  createOutputSections<LP>();

  // After this point, we create no new segments; HOWEVER, we might
  // yet create branch-range extension thunks for architectures whose
  // hardware call instructions have limited range, e.g., ARM(64).
  // The thunks are created as InputSections interspersed among
  // the ordinary __TEXT,_text InputSections.
  sortSegmentsAndSections();
  createLoadCommands<LP>();
  finalizeAddresses();
  if (isRelocatable)
    finalizeRelocatableOutput();

  llvm::thread mapFileWriter([&] {
    if (LLVM_ENABLE_THREADS && config->timeTraceEnabled)
      timeTraceProfilerInitialize(config->timeTraceGranularity, "writeMapFile");
    writeMapFile();
    if (LLVM_ENABLE_THREADS && config->timeTraceEnabled)
      timeTraceProfilerFinishThread();
  });

  if (!isRelocatable) {
    finalizeLinkEditSegment();
    validateFixedVMReservations();
  }
  writeOutputFile();
  mapFileWriter.join();
}

template <class LP> void macho::writeResult() { Writer().run<LP>(); }

void macho::resetWriter() { LCDylib::resetInstanceCount(); }

void macho::createSyntheticSections() {
  in.header = make<MachHeaderSection>();
  // Materialize cstring and objcMethname sections
  in.cStringSection = in.getOrCreateCStringSection(section_names::cString);
  in.objcMethnameSection = cast<DeduplicatedCStringSection>(
      in.getOrCreateCStringSection(section_names::objcMethname,
                                   /*forceDedupStrings=*/true));
  in.wordLiteralSection = make<WordLiteralSection>();
  if (config->emitChainedFixups) {
    in.chainedFixups = make<ChainedFixupsSection>();
  } else {
    in.rebase = make<RebaseSection>();
    in.binding = make<BindingSection>();
    in.weakBinding = make<WeakBindingSection>();
    in.lazyBinding = make<LazyBindingSection>();
    in.lazyPointers = make<LazyPointerSection>();
    in.stubHelper = make<StubHelperSection>();
  }
  in.exports = make<ExportSection>();
  in.got = make<GotSection>();
  if (config->arch() == AK_arm64e)
    in.authGot = make<AuthGotSection>();
  in.stubs = make<StubsSection>();
  in.objcStubs = make<ObjCStubsSection>();
  in.unwindInfo = makeUnwindInfoSection();
  in.objCImageInfo = make<ObjCImageInfoSection>();
  in.initOffsets = make<InitOffsetsSection>();
  in.objcMethList = make<ObjCMethListSection>();

  // This section contains space for just a single word, and will be used by
  // dyld to cache an address to the image loader it uses.
  uint8_t *arr = bAlloc().Allocate<uint8_t>(target->wordSize);
  memset(arr, 0, target->wordSize);
  in.imageLoaderCache = makeSyntheticInputSection(
      segment_names::data, section_names::data, S_REGULAR,
      ArrayRef<uint8_t>{arr, target->wordSize},
      /*align=*/target->wordSize);
  assert(in.imageLoaderCache->live);
}

OutputSection *macho::firstTLVDataSection = nullptr;

template void macho::writeResult<LP64>();
template void macho::writeResult<ILP32>();
template void macho::writeResult<BEILP32>();
