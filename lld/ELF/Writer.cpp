//===- Writer.cpp ---------------------------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "Writer.h"
#include "AArch64ErrataFix.h"
#include "ARMErrataFix.h"
#include "BPSectionOrderer.h"
#include "CallGraphSort.h"
#include "Config.h"
#include "IA16Segelf.h"
#include "InputFiles.h"
#include "LinkerScript.h"
#include "MapFile.h"
#include "OutputSections.h"
#include "Relocations.h"
#include "SymbolTable.h"
#include "Symbols.h"
#include "SyntheticSections.h"
#include "Target.h"
#include "lld/Common/Arrays.h"
#include "lld/Common/CommonLinkerContext.h"
#include "lld/Common/Filesystem.h"
#include "lld/Common/Parallel.h"
#include "lld/Common/Strings.h"
#include "llvm/ADT/STLExtras.h"
#include "llvm/ADT/SmallPtrSet.h"
#include "llvm/ADT/StringMap.h"
#include "llvm/Config/llvm-config.h"
#include "llvm/MC/OMFWriter.h"
#include "llvm/Support/BLAKE3.h"
#include "llvm/Support/Parallel.h"
#include "llvm/Support/Path.h"
#include "llvm/Support/Process.h"
#include "llvm/Support/RandomNumberGenerator.h"
#include "llvm/Support/TimeProfiler.h"
#include "llvm/Support/xxhash.h"
#include <climits>

#define DEBUG_TYPE "lld"

using namespace llvm;
using namespace llvm::ELF;
using namespace llvm::object;
using namespace llvm::support;
using namespace llvm::support::endian;
using namespace lld;
using namespace lld::elf;

namespace {
struct FixedLELayout {
  static constexpr uint32_t PageSize = 4096;
  static constexpr uint32_t HeaderOffset = 0x40;
  static constexpr uint32_t ObjectOffset = 0xac;
  static constexpr uint32_t ObjectSize = 24;
  static constexpr uint32_t VirtualBase = 0xc0000000;
  static constexpr uint32_t TextAddress = 0xc0110000;
  static constexpr StringRef SectionNames[] = {".text", ".rodata", ".data",
                                               ".bss"};

  SmallVector<OutputSection *, 4> sections;
  uint32_t pageCount = 0;
  uint32_t dataPageCount = 0;
  uint32_t lastPageSize = 0;
  uint32_t pageMapOffset = 0;
  uint32_t fixupOffset = 0;
  uint32_t nameOffset = 0;
  uint32_t entryOffset = 0;
  uint32_t importOffset = 0;
  uint32_t dataOffset = 0;
};

// The writer writes a SymbolTable result to a file.
class Writer {
public:

  Writer(Ctx &ctx) : ctx(ctx), buffer(ctx.e.outputBuffer), tc(ctx) {}

  void run();

private:
  void addSectionSymbols();
  void sortSections();
  void resolveShfLinkOrder();
  void finalizeAddressDependentContent();
  void optimizeBasicBlockJumps();
  void sortInputSections();
  void sortOrphanSections();
  void finalizeSections();
  void checkExecuteOnly();
  void checkExecuteOnlyReport();
  void setReservedSymbolSections();

  SmallVector<std::unique_ptr<PhdrEntry>, 0> createPhdrs();
  void addPhdrForSection(unsigned shType, unsigned pType, unsigned pFlags);
  void assignFileOffsets();
  void assignFileOffsetsBinary();
  void assignFileOffsetsELKS();
  void assignFileOffsetsMZ();
  void assignFileOffsetsOMF();
  void assignFileOffsetsROM();
  void assignFileOffsetsNE();
  void assignFileOffsetsLE();
  template <class ELFT> void writeSectionsNE();
  template <class ELFT> void writeSectionsLE();
  void setPhdrs();
  void checkSections();
  void fixSectionAlignments();
  void openFile();
  void writeTrapInstr();
  template <class ELFT> void writeHeader();
  template <class ELFT> void writeSections();
  template <class ELFT> void writeSectionsBinary();
  template <class ELFT> void writeSectionsELKS();
  template <class ELFT> void writeSectionsMZ();
  template <class ELFT> void writeSectionsOMF();
  template <class ELFT> void writeSectionsROM();
  void writeBuildId();

  Ctx &ctx;
  std::unique_ptr<FileOutputBuffer> &buffer;
  // ThunkCreator holds Thunks that are used at writeTo time.
  ThunkCreator tc;

  void addRelIpltSymbols();
  void addStartEndSymbols();
  void addStartStopSymbols(OutputSection &osec);

  uint64_t fileSize;
  uint64_t sectionHeaderOff;
  FixedLELayout le;
  uint64_t mzHeaderSize = 0;

  // MZ relocation table entries: (fileOffset, segmentInImage).
  // Each entry tells the DOS loader where to apply a segment fixup.
  SmallVector<std::pair<uint16_t, uint16_t>, 0> mzRelocations;

  struct NEFixup {
    uint16_t source, module, target;
    uint8_t type, flags;
    int64_t addend;
  };
  DenseMap<OutputSection *, SmallVector<NEFixup, 0>> neFixups;
  SmallVector<uint16_t, 0> neModules;
  // Windows 95 treats a module name at offset zero as absent.
  SmallVector<uint8_t, 0> neNames{0};
  OutputSection *neDataSection = nullptr;
  std::unique_ptr<OutputSection> neEmptyDataSection;
  uint64_t neDataBase = 0, neDataSize = 0, neDataFileSize = 0;
  uint64_t neDataOffset = 0;
};
} // anonymous namespace

void elf::writeResult(Ctx &ctx) { Writer(ctx).run(); }

static void
removeEmptyPTLoad(Ctx &ctx, SmallVector<std::unique_ptr<PhdrEntry>, 0> &phdrs) {
  auto it = std::stable_partition(phdrs.begin(), phdrs.end(), [&](auto &p) {
    if (p->p_type != PT_LOAD)
      return true;
    if (!p->firstSec)
      return false;
    uint64_t size = p->lastSec->addr + p->lastSec->size - p->firstSec->addr;
    return size != 0;
  });

  // Clear OutputSection::ptLoad for sections contained in removed
  // segments.
  DenseSet<PhdrEntry *> removed;
  for (auto it2 = it; it2 != phdrs.end(); ++it2)
    removed.insert(it2->get());
  for (OutputSection *sec : ctx.outputSections)
    if (removed.contains(sec->ptLoad))
      sec->ptLoad = nullptr;
  phdrs.erase(it, phdrs.end());
}

static Defined *addOptionalRegular(Ctx &ctx, StringRef name, OutputSection *sec,
                                   uint64_t val, uint8_t stOther = STV_HIDDEN) {
  Symbol *s = ctx.symtab->find(name);
  if (!s || s->isDefined() || s->isCommon())
    return nullptr;

  ctx.synthesizedSymbols.push_back(s);
  s->resolve(ctx, Defined{ctx.internalFile, StringRef(), STB_GLOBAL, stOther,
                          STT_NOTYPE, val,
                          /*size=*/0, sec ? &sec->anchor : nullptr});
  s->isUsedInRegularObj = true;
  return cast<Defined>(s);
}

// The linker is expected to define some symbols depending on
// the linking result. This function defines such symbols.
void elf::addReservedSymbols(Ctx &ctx) {
  if (ctx.arg.emachine == EM_MIPS) {
    auto addAbsolute = [&](StringRef name) {
      Symbol *sym =
          ctx.symtab->addSymbol(Defined{ctx.internalFile, name, STB_GLOBAL,
                                        STV_HIDDEN, STT_NOTYPE, 0, 0, nullptr});
      sym->isUsedInRegularObj = true;
      return cast<Defined>(sym);
    };
    // Define _gp for MIPS. st_value of _gp symbol will be updated by Writer
    // so that it points to an absolute address which by default is relative
    // to GOT. Default offset is 0x7ff0.
    // See "Global Data Symbols" in Chapter 6 in the following document:
    // ftp://www.linux-mips.org/pub/linux/mips/doc/ABI/mipsabi.pdf
    ctx.sym.mipsGp = addAbsolute("_gp");

    // On MIPS O32 ABI, _gp_disp is a magic symbol designates offset between
    // start of function and 'gp' pointer into GOT.
    if (ctx.symtab->find("_gp_disp"))
      ctx.sym.mipsGpDisp = addAbsolute("_gp_disp");

    // The __gnu_local_gp is a magic symbol equal to the current value of 'gp'
    // pointer. This symbol is used in the code generated by .cpload pseudo-op
    // in case of using -mno-shared option.
    // https://sourceware.org/ml/binutils/2004-12/msg00094.html
    if (ctx.symtab->find("__gnu_local_gp"))
      ctx.sym.mipsLocalGp = addAbsolute("__gnu_local_gp");
  } else if (ctx.arg.isIA16) {
    // __DGROUP__ is the paragraph base address of the near-data segment group.
    // CRT0 uses it to initialise DS: MOV AX, __DGROUP__ / MOV DS, AX.
    // The actual section pointer is patched up later in setSymbolValues().
    ctx.sym.ia16Dgroup =
        addOptionalRegular(ctx, "__DGROUP__", ctx.out.elfHeader.get(), 0,
                           STV_DEFAULT);
  } else if (ctx.arg.emachine == EM_PPC) {
    // glibc *crt1.o has a undefined reference to _SDA_BASE_. Since we don't
    // support Small Data Area, define it arbitrarily as 0.
    addOptionalRegular(ctx, "_SDA_BASE_", nullptr, 0, STV_HIDDEN);
  } else if (ctx.arg.emachine == EM_PPC64) {
    addPPC64SaveRestore(ctx);
  }

  // The Power Architecture 64-bit v2 ABI defines a TableOfContents (TOC) which
  // combines the typical ELF GOT with the small data sections. It commonly
  // includes .got .toc .sdata .sbss. The .TOC. symbol replaces both
  // _GLOBAL_OFFSET_TABLE_ and _SDA_BASE_ from the 32-bit ABI. It is used to
  // represent the TOC base which is offset by 0x8000 bytes from the start of
  // the .got section.
  // We do not allow _GLOBAL_OFFSET_TABLE_ to be defined by input objects as the
  // correctness of some relocations depends on its value.
  StringRef gotSymName =
      (ctx.arg.emachine == EM_PPC64) ? ".TOC." : "_GLOBAL_OFFSET_TABLE_";

  if (Symbol *s = ctx.symtab->find(gotSymName)) {
    if (s->isDefined()) {
      ErrAlways(ctx) << s->file << " cannot redefine linker defined symbol '"
                     << gotSymName << "'";
      return;
    }

    uint64_t gotOff = 0;
    if (ctx.arg.emachine == EM_PPC64)
      gotOff = 0x8000;

    s->resolve(ctx, Defined{ctx.internalFile, StringRef(), STB_GLOBAL,
                            STV_HIDDEN, STT_NOTYPE, gotOff, /*size=*/0,
                            &ctx.out.elfHeader->anchor});
    ctx.sym.globalOffsetTable = cast<Defined>(s);
  }

  // __ehdr_start is the location of ELF file headers. Note that we define
  // this symbol unconditionally even when using a linker script, which
  // differs from the behavior implemented by GNU linker which only define
  // this symbol if ELF headers are in the memory mapped segment.
  addOptionalRegular(ctx, "__ehdr_start", ctx.out.elfHeader.get(), 0,
                     STV_HIDDEN);

  // __executable_start is not documented, but the expectation of at
  // least the Android libc is that it points to the ELF header.
  addOptionalRegular(ctx, "__executable_start", ctx.out.elfHeader.get(), 0,
                     STV_HIDDEN);

  // __dso_handle symbol is passed to cxa_finalize as a marker to identify
  // each DSO. The address of the symbol doesn't matter as long as they are
  // different in different DSOs, so we chose the start address of the DSO.
  addOptionalRegular(ctx, "__dso_handle", ctx.out.elfHeader.get(), 0,
                     STV_HIDDEN);

  // If linker script do layout we do not need to create any standard symbols.
  if (ctx.script->hasSectionsCommand)
    return;

  auto add = [&](StringRef s, int64_t pos) {
    return addOptionalRegular(ctx, s, ctx.out.elfHeader.get(), pos,
                              STV_DEFAULT);
  };

  ctx.sym.bss = add("__bss_start", 0);
  ctx.sym.end1 = add("end", -1);
  ctx.sym.end2 = add("_end", -1);
  ctx.sym.etext1 = add("etext", -1);
  ctx.sym.etext2 = add("_etext", -1);
  ctx.sym.edata1 = add("edata", -1);
  ctx.sym.edata2 = add("_edata", -1);
}

static void demoteDefined(Defined &sym, DenseMap<InputSection *, size_t> &map) {
  if (map.empty())
    for (auto [i, sec] : llvm::enumerate(sym.file->getSections()))
      map.try_emplace(sec, i);
  // Change WEAK to GLOBAL so that if a scanned relocation references sym,
  // maybeReportUndefined will report an error.
  uint8_t binding = sym.isWeak() ? uint8_t(STB_GLOBAL) : sym.binding;
  Undefined(sym.file, sym.getName(), binding, sym.stOther, sym.type,
            /*discardedSecIdx=*/map.lookup(sym.section))
      .overwrite(sym);
  // Eliminate from the symbol table, otherwise we would leave an undefined
  // symbol if the symbol is unreferenced in the absence of GC.
  sym.isUsedInRegularObj = false;
}

// If all references to a DSO happen to be weak, the DSO is not added to
// DT_NEEDED. If that happens, replace ShardSymbol with Undefined to avoid
// dangling references to an unneeded DSO. Use a weak binding to avoid
// --no-allow-shlib-undefined diagnostics. Similarly, demote lazy symbols.
//
// In addition, demote symbols defined in discarded sections, so that
// references to /DISCARD/ discarded symbols will lead to errors.
static void demoteSymbolsAndComputeIsPreemptible(Ctx &ctx) {
  llvm::TimeTraceScope timeScope("Demote symbols");
  ArrayRef<Symbol *> syms = ctx.symtab->getSymbols();
  constexpr size_t chunkSize = 4096;
  parallelFor(0, (syms.size() + chunkSize - 1) / chunkSize, [&](size_t c) {
    DenseMap<InputFile *, DenseMap<InputSection *, size_t>> sectionIndexMap;
    size_t begin = c * chunkSize;
    for (Symbol *sym :
         syms.slice(begin, std::min(chunkSize, syms.size() - begin))) {
      if (auto *d = dyn_cast<Defined>(sym)) {
        if (d->section && !d->section->isLive())
          demoteDefined(*d, sectionIndexMap[d->file]);
      } else {
        auto *s = dyn_cast<SharedSymbol>(sym);
        if (sym->isLazy() || (s && !cast<SharedFile>(s->file)->isNeeded)) {
          uint8_t binding = sym->isLazy() ? sym->binding : uint8_t(STB_WEAK);
          Undefined(ctx.internalFile, sym->getName(), binding, sym->stOther,
                    sym->type)
              .overwrite(*sym);
          sym->versionId = VER_NDX_GLOBAL;
        }
      }

      sym->isPreemptible = (sym->isUndefined() || sym->isExported) &&
                           computeIsPreemptible(ctx, *sym);
    }
  });
}

static OutputSection *findSection(Ctx &ctx, StringRef name) {
  for (SectionCommand *cmd : ctx.script->sectionCommands)
    if (auto *osd = dyn_cast<OutputDesc>(cmd))
      if (osd->osec.name == name)
        return &osd->osec;
  return nullptr;
}

static bool checkMZPC16SegmentOrigins(Ctx &ctx);

// The main function of the writer.
void Writer::run() {
  // Now that we have a complete set of output sections. This function
  // completes section contents. For example, we need to add strings
  // to the string table, and add entries to .got and .plt.
  // finalizeSections does that.
  finalizeSections();
  checkExecuteOnly();
  checkExecuteOnlyReport();

  // If --compressed-debug-sections is specified, compress .debug_* sections.
  // Do it right now because it changes the size of output sections.
  for (OutputSection *sec : ctx.outputSections)
    invokeELFT(sec->maybeCompress, ctx);

  if (ctx.script->hasSectionsCommand)
    ctx.script->allocateHeaders(ctx.phdrs);

  // Remove empty PT_LOAD to avoid causing the dynamic linker to try to mmap a
  // 0 sized region. This has to be done late since only after assignAddresses
  // we know the size of the sections.
  removeEmptyPTLoad(ctx, ctx.phdrs);

  if (ctx.arg.oFormatOMF)
    assignFileOffsetsOMF();
  else if (ctx.arg.oFormatMZ)
    assignFileOffsetsMZ();
  else if (ctx.arg.oFormatELKS)
    assignFileOffsetsELKS();
  else if (ctx.arg.oFormatROM)
    assignFileOffsetsROM();
  else if (ctx.arg.oFormatNE)
    assignFileOffsetsNE();
  else if (ctx.arg.oFormatLE)
    assignFileOffsetsLE();
  else if (!ctx.arg.oFormatBinary)
    assignFileOffsets();
  else
    assignFileOffsetsBinary();

  setPhdrs();

  // Handle --print-map(-M)/--Map and --cref. Dump them before checkSections()
  // because the files may be useful in case checkSections() or openFile()
  // fails, for example, due to an erroneous file size.
  writeMapAndCref(ctx);

  // Handle --print-memory-usage option.
  if (ctx.arg.printMemoryUsage)
    ctx.script->printMemoryUsage(ctx.e.outs());

  if (ctx.arg.checkSections)
    checkSections();

  // Reject near calls between executable MZ sections with different physical
  // segment origins before opening or writing the output file.
  if (ctx.arg.oFormatMZ && checkMZPC16SegmentOrigins(ctx))
    return;

  // It does not make sense try to open the file if we have error already.
  if (errCount(ctx))
    return;

  {
    llvm::TimeTraceScope timeScope("Write output file");
    // Write the result down to a file.
    openFile();
    if (errCount(ctx))
      return;

    if (ctx.arg.oFormatOMF) {
      invokeELFT(writeSectionsOMF, );
    } else if (ctx.arg.oFormatMZ) {
      invokeELFT(writeSectionsMZ, );
    } else if (ctx.arg.oFormatELKS) {
      invokeELFT(writeSectionsELKS, );
    } else if (ctx.arg.oFormatROM) {
      invokeELFT(writeSectionsROM, );
    } else if (ctx.arg.oFormatNE) {
      invokeELFT(writeSectionsNE, );
    } else if (ctx.arg.oFormatLE) {
      invokeELFT(writeSectionsLE, );
    } else if (!ctx.arg.oFormatBinary) {
      if (ctx.arg.zSeparate != SeparateSegmentKind::None)
        writeTrapInstr();
      invokeELFT(writeHeader, );
      invokeELFT(writeSections, );
    } else {
      invokeELFT(writeSectionsBinary, );
    }

    // Backfill .note.gnu.build-id section content. This is done at last
    // because the content is usually a hash value of the entire output file.
    writeBuildId();
    if (errCount(ctx))
      return;

    // Capture output for the embedded unoptimized dynamic debugging relocatable
    // link.
    // Otherwise, with -o -, write to lld::outs() (the stdoutOS argument of
    // link()) instead of committing the buffer, which would write to the
    // process's stdout.
    if (ctx.inDynDbgLink && !ctx.arg.oFormatOMF)
      ctx.dynDbgOutput = std::move(buffer);
    else if (ctx.arg.outputFile == "-" && !ctx.arg.oFormatOMF) {
      ctx.e.outs() << StringRef(
          reinterpret_cast<const char *>(buffer->getBufferStart()),
          buffer->getBufferSize());
    } else if (!ctx.e.disableOutput && !ctx.arg.oFormatOMF) {
      if (auto e = buffer->commit())
        Err(ctx) << "failed to write output '" << buffer->getPath()
                 << "': " << std::move(e);
    }

    if (!ctx.arg.cmseOutputLib.empty())
      invokeELFT(writeARMCmseImportLib, ctx);
  }
}

static bool retainKeepsInSymtab(Ctx &ctx, const Symbol &sym) {
  if (sym.hasFlag(USED) && ctx.arg.copyRelocs)
    return true;
  return ctx.arg.retainSymbols->contains(sym.getName());
}

static bool shouldKeepInSymtab(Ctx &ctx, const Defined &sym) {
  if (sym.isSection())
    return false;

  // If --emit-reloc or -r is given, preserve symbols referenced by relocations
  // from live sections.
  if (sym.hasFlag(USED) && ctx.arg.copyRelocs)
    return true;

  // Exclude local symbols pointing to .ARM.exidx sections.
  // They are probably mapping symbols "$d", which are optional for these
  // sections. After merging the .ARM.exidx sections, some of these symbols
  // may become dangling. The easiest way to avoid the issue is not to add
  // them to the symbol table from the beginning.
  if (ctx.arg.emachine == EM_ARM && sym.section &&
      sym.section->type == SHT_ARM_EXIDX)
    return false;

  if (ctx.arg.discard == DiscardPolicy::None)
    return true;
  if (ctx.arg.discard == DiscardPolicy::All)
    return false;

  // In ELF assembly .L symbols are normally discarded by the assembler.
  // If the assembler fails to do so, the linker discards them if
  // * --discard-locals is used.
  // * The symbol is in a SHF_MERGE section, which is normally the reason for
  //   the assembler keeping the .L symbol.
  if (sym.getName().starts_with(".L") &&
      (ctx.arg.discard == DiscardPolicy::Locals ||
       (sym.section && (sym.section->flags & SHF_MERGE))))
    return false;
  // If --retain-symbols-file= is specified, keep in .symtab only listed symbols
  // plus those referenced by emitted relocations.
  if (LLVM_UNLIKELY(ctx.arg.retainSymbols))
    return retainKeepsInSymtab(ctx, sym);
  return true;
}

bool elf::includeInSymtab(Ctx &ctx, const Symbol &b) {
  if (auto *d = dyn_cast<Defined>(&b)) {
    // Always include absolute symbols.
    InputSection *sec = d->section;
    if (!sec)
      return true;
    assert(sec->isLive());

    if (auto *s = dyn_cast<MergeInputSection>(sec))
      return d->isSection() || s->getSectionPiece(d->value).live;
    return true;
  }
  return b.hasFlag(USED) || !ctx.arg.gcSections;
}

// Scan local symbols to:
//
// - demote symbols defined relative to /DISCARD/ discarded input sections so
//   that relocations referencing them will lead to errors.
// - copy eligible symbols to .symTab
static void demoteAndCopyLocalSymbols(Ctx &ctx) {
  llvm::TimeTraceScope timeScope("Add local symbols");
  auto symsVec =
      std::make_unique<SmallVector<Symbol *, 0>[]>(ctx.objectFiles.size());
  parallelForFineGrained(ctx.objectFiles.size(), [&](size_t i) {
    DenseMap<InputSection *, size_t> sectionIndexMap;
    for (Symbol *b : ctx.objectFiles[i]->getLocalSymbols()) {
      assert(b->isLocal() && "should have been caught in initializeSymbols()");
      auto *dr = dyn_cast<Defined>(b);
      if (!dr)
        continue;

      if (dr->section && !dr->section->isLive())
        demoteDefined(*dr, sectionIndexMap);
      else if (ctx.in.symTab && includeInSymtab(ctx, *b) &&
               shouldKeepInSymtab(ctx, *dr))
        symsVec[i].push_back(b);
    }
  });
  for (size_t i = 0, e = ctx.objectFiles.size(); i != e; ++i) {
    // For -r, synthesize an STT_FILE named after the input file for an input
    // that contributes local symbols but no STT_FILE, so that its symbols are
    // not attributed to another file's STT_FILE (matching GNU ld).
    // --discard-all discards STT_FILE symbols.
    auto &syms = symsVec[i];
    if (ctx.arg.relocatable && ctx.arg.discard != DiscardPolicy::All &&
        !syms.empty() &&
        llvm::none_of(syms, [](Symbol *s) { return s->isFile(); })) {
      InputFile *file = ctx.objectFiles[i];
      ctx.in.symTab->addSymbol(
          makeDefined(file, sys::path::filename(file->getName()), STB_LOCAL,
                      /*stOther=*/0, STT_FILE, /*value=*/0,
                      /*size=*/0, nullptr));
    }
    for (Symbol *sym : syms)
      ctx.in.symTab->addSymbol(sym);
  }
}

// Create a section symbol for each output section so that we can represent
// relocations that point to the section. If we know that no relocation is
// referring to a section (that happens if the section is a synthetic one), we
// don't create a section symbol for that section.
void Writer::addSectionSymbols() {
  for (SectionCommand *cmd : ctx.script->sectionCommands) {
    auto *osd = dyn_cast<OutputDesc>(cmd);
    if (!osd)
      continue;
    OutputSection &osec = osd->osec;
    InputSection *isec = nullptr;
    // Iterate over all input sections and add a STT_SECTION symbol if any input
    // section may be a relocation target.
    for (SectionCommand *cmd : osec.commands) {
      auto *isd = dyn_cast<InputSectionDescription>(cmd);
      if (!isd)
        continue;
      for (InputSection *s : isd->sections) {
        // Relocations are not using REL[A] section symbols.
        if (isStaticRelSecType(s->type))
          continue;

        // Unlike other synthetic sections, mergeable output sections contain
        // data copied from input sections, and there may be a relocation
        // pointing to its contents if -r or --emit-reloc is given.
        if (isa<SyntheticSection>(s) && !(s->flags & SHF_MERGE))
          continue;

        isec = s;
        break;
      }
    }
    if (!isec)
      continue;

    // Set the symbol to be relative to the output section so that its st_value
    // equals the output section address. Note, there may be a gap between the
    // start of the output section and isec.
    ctx.in.symTab->addSymbol(makeDefined(isec->file, "", STB_LOCAL,
                                         /*stOther=*/0, STT_SECTION,
                                         /*value=*/0, /*size=*/0,
                                         &osec.anchor));
  }
}

// Returns true if this is a variant of .data.rel.ro.
static bool isRelRoDataSection(Ctx &ctx, StringRef secName) {
  if (!secName.consume_front(".data.rel.ro"))
    return false;
  if (secName.empty())
    return true;
  // If -z keep-data-section-prefix is specified, additionally allow
  // '.data.rel.ro.hot' and '.data.rel.ro.unlikely'.
  if (ctx.arg.zKeepDataSectionPrefix)
    return secName == ".hot" || secName == ".unlikely";
  return false;
}

// Today's loaders have a feature to make segments read-only after
// processing dynamic relocations to enhance security. PT_GNU_RELRO
// is defined for that.
//
// This function returns true if a section needs to be put into a
// PT_GNU_RELRO segment.
static bool isRelroSection(Ctx &ctx, const OutputSection *sec) {
  if (!ctx.arg.zRelro)
    return false;
  if (sec->relro)
    return true;

  uint64_t flags = sec->flags;

  // Non-allocatable or non-writable sections don't need RELRO because
  // they are not writable or not even mapped to memory in the first place.
  // RELRO is for sections that are essentially read-only but need to
  // be writable only at process startup to allow dynamic linker to
  // apply relocations.
  if (!(flags & SHF_ALLOC) || !(flags & SHF_WRITE))
    return false;

  // Once initialized, TLS data segments are used as data templates
  // for a thread-local storage. For each new thread, runtime
  // allocates memory for a TLS and copy templates there. No thread
  // are supposed to use templates directly. Thus, it can be in RELRO.
  if (flags & SHF_TLS)
    return true;

  // .init_array, .preinit_array and .fini_array contain pointers to
  // functions that are executed on process startup or exit. These
  // pointers are set by the static linker, and they are not expected
  // to change at runtime. But if you are an attacker, you could do
  // interesting things by manipulating pointers in .fini_array, for
  // example. So they are put into RELRO.
  uint32_t type = sec->type;
  if (type == SHT_INIT_ARRAY || type == SHT_FINI_ARRAY ||
      type == SHT_PREINIT_ARRAY)
    return true;

  // .got contains pointers to external symbols. They are resolved by
  // the dynamic linker when a module is loaded into memory, and after
  // that they are not expected to change. So, it can be in RELRO.
  if (ctx.in.got && sec == ctx.in.got->getParent())
    return true;

  // .toc is a GOT-ish section for PowerPC64. Their contents are accessed
  // through r2 register, which is reserved for that purpose. Since r2 is used
  // for accessing .got as well, .got and .toc need to be close enough in the
  // virtual address space. Usually, .toc comes just after .got. Since we place
  // .got into RELRO, .toc needs to be placed into RELRO too.
  if (sec->name == ".toc")
    return true;

  // .got.plt contains pointers to external function symbols. They are
  // by default resolved lazily, so we usually cannot put it into RELRO.
  // However, if "-z now" is given, the lazy symbol resolution is
  // disabled, which enables us to put it into RELRO.
  if (sec == ctx.in.gotPlt->getParent())
    return ctx.arg.zNow;

  if (ctx.in.relroPadding && sec == ctx.in.relroPadding->getParent())
    return true;

  // .dynamic section contains data for the dynamic linker, and
  // there's no need to write to it at runtime, so it's better to put
  // it into RELRO.
  if (sec->name == ".dynamic")
    return true;

  // Sections with some special names are put into RELRO. This is a
  // bit unfortunate because section names shouldn't be significant in
  // ELF in spirit. But in reality many linker features depend on
  // magic section names.
  StringRef s = sec->name;

  bool abiAgnostic = isRelRoDataSection(ctx, s) || s == ".bss.rel.ro" ||
                     s == ".ctors" || s == ".dtors" || s == ".jcr" ||
                     s == ".eh_frame" || s == ".fini_array" ||
                     s == ".init_array" || s == ".preinit_array";

  bool abiSpecific =
      ctx.arg.osabi == ELFOSABI_OPENBSD && s == ".openbsd.randomdata";

  return abiAgnostic || abiSpecific;
}

// We compute a rank for each section. The rank indicates where the
// section should be placed in the file.  Instead of using simple
// numbers (0,1,2...), we use a series of flags. One for each decision
// point when placing the section.
// Using flags has two key properties:
// * It is easy to check if a give branch was taken.
// * It is easy two see how similar two ranks are (see getRankProximity).
enum RankFlags {
  RF_NOT_ADDR_SET = 1 << 27,
  RF_NOT_ALLOC = 1 << 26,
  RF_LARGE_EXEC_WRITE = 1 << 16,
  RF_LARGE_ALT = 1 << 15,
  RF_WRITE = 1 << 14,
  RF_EXEC_WRITE = 1 << 13,
  RF_EXEC = 1 << 12,
  RF_RODATA = 1 << 11,
  RF_LARGE_EXEC = 1 << 10,
  RF_LARGE = 1 << 9,
  RF_NOT_RELRO = 1 << 8,
  RF_NOT_TLS = 1 << 7,
  RF_BSS = 1 << 6,
};

unsigned elf::getSectionRank(Ctx &ctx, OutputSection &osec) {
  unsigned rank = 0;

  // We want to put section specified by -T option first, so we
  // can start assigning VA starting from them later.
  if (ctx.arg.sectionStartMap.contains(osec.name))
    return rank;
  rank |= RF_NOT_ADDR_SET;

  // Allocatable sections go first to reduce the total PT_LOAD size and
  // so debug info doesn't change addresses in actual code.
  if (!(osec.flags & SHF_ALLOC))
    return rank | RF_NOT_ALLOC;

  // Sort sections based on their access permission in the following
  // order: R, RX, RXW, RW(RELRO), RW(non-RELRO).
  //
  // Read-only sections come first such that they go in the PT_LOAD covering the
  // program headers at the start of the file.
  //
  // The layout for writable sections is PT_LOAD(PT_GNU_RELRO(.data.rel.ro
  // .bss.rel.ro) | .data .bss), where | marks where page alignment happens.
  // An alternative ordering is PT_LOAD(.data | PT_GNU_RELRO( .data.rel.ro
  // .bss.rel.ro) | .bss), but it may waste more bytes due to 2 alignment
  // places.
  bool isExec = osec.flags & SHF_EXECINSTR;
  bool isWrite = osec.flags & SHF_WRITE;
  bool isLarge = osec.flags & SHF_X86_64_LARGE && ctx.arg.emachine == EM_X86_64;

  if (!isWrite && !isExec) {
    // By default, place large sections after .bss in the order
    // .ltext/.lrodata/.ldata/.lbss, away from small sections and the ELF
    // header. .ltext is first as small code may reference it with 32-bit
    // relocations. -z nolrodata-after-bss places .ltext/.lrodata before .rodata
    // instead.
    if (isLarge)
      rank |= ctx.arg.zLrodataAfterBss ? RF_LARGE_ALT : 0;
    else
      rank |= ctx.arg.zLrodataAfterBss ? 0 : RF_LARGE;

    if (osec.name == ".interp")
      rank |= 1;
    // Put .note sections at the beginning so that they are likely to be
    // included in a truncate core file. In particular, .note.gnu.build-id, if
    // available, can identify the object file.
    else if (osec.type == SHT_NOTE)
      rank |= 2;
    // Make PROGBITS sections (e.g .rodata .eh_frame) closer to .text to
    // alleviate relocation overflow pressure. Large special sections such as
    // .dynstr and .dynsym can be away from .text.
    else if (osec.type != SHT_PROGBITS)
      rank |= 3;
    else
      rank |= RF_RODATA;
  } else if (isExec) {
    // Place readonly .ltext before .lrodata and writable .ltext after .lbss to
    // keep writable and readonly segments separate.
    if (isLarge) {
      rank |= isWrite ? RF_LARGE_EXEC_WRITE : RF_LARGE_EXEC;
      if (ctx.arg.zLrodataAfterBss)
        rank |= RF_LARGE_ALT;
    } else {
      rank |= isWrite ? RF_EXEC_WRITE : RF_EXEC;
    }
  } else {
    rank |= RF_WRITE;
    // The TLS initialization block needs to be a single contiguous block. Place
    // TLS sections directly before the other RELRO sections.
    if (!(osec.flags & SHF_TLS))
      rank |= RF_NOT_TLS;
    if (isRelroSection(ctx, &osec))
      osec.relro = true;
    else
      rank |= RF_NOT_RELRO;
    // Place .ldata and .lbss after .bss. Making .bss closer to .text
    // alleviates relocation overflow pressure.
    if (isLarge)
      rank |= ctx.arg.zLrodataAfterBss ? RF_LARGE_ALT : RF_LARGE;
  }

  // Within TLS sections, or within other RelRo sections, or within non-RelRo
  // sections, place non-NOBITS sections first.
  if (osec.type == SHT_NOBITS)
    rank |= RF_BSS;

  // Some architectures have additional ordering restrictions for sections
  // within the same PT_LOAD.
  if (ctx.arg.emachine == EM_PPC64) {
    // PPC64 has a number of special SHT_PROGBITS+SHF_ALLOC+SHF_WRITE sections
    // that we would like to make sure appear is a specific order to maximize
    // their coverage by a single signed 16-bit offset from the TOC base
    // pointer.
    StringRef name = osec.name;
    if (name == ".got")
      rank |= 1;
    else if (name == ".toc")
      rank |= 2;
  }

  if (ctx.arg.emachine == EM_MIPS) {
    if (osec.name != ".got")
      rank |= 1;
    // All sections with SHF_MIPS_GPREL flag should be grouped together
    // because data in these sections is addressable with a gp relative address.
    if (osec.flags & SHF_MIPS_GPREL)
      rank |= 2;
  }

  if (ctx.arg.emachine == EM_RISCV) {
    // .sdata and .sbss are placed closer to make GP relaxation more profitable
    // and match GNU ld.
    StringRef name = osec.name;
    if (name == ".sdata" || (osec.type == SHT_NOBITS && name != ".sbss"))
      rank |= 1;
  }

  return rank;
}

static bool compareSections(Ctx &ctx, const SectionCommand *aCmd,
                            const SectionCommand *bCmd) {
  const OutputSection *a = &cast<OutputDesc>(aCmd)->osec;
  const OutputSection *b = &cast<OutputDesc>(bCmd)->osec;

  if (a->sortRank != b->sortRank)
    return a->sortRank < b->sortRank;

  if (!(a->sortRank & RF_NOT_ADDR_SET))
    return ctx.arg.sectionStartMap.lookup(a->name) <
           ctx.arg.sectionStartMap.lookup(b->name);
  return false;
}

void PhdrEntry::add(OutputSection *sec) {
  lastSec = sec;
  if (!firstSec)
    firstSec = sec;
  p_align = std::max(p_align, sec->addralign);
  if (p_type == PT_LOAD)
    sec->ptLoad = this;
}

// A statically linked position-dependent executable should only contain
// IRELATIVE relocations and no other dynamic relocations. Encapsulation symbols
// __rel[a]_iplt_{start,end} will be defined for .rel[a].dyn, to be
// processed by the libc runtime. Other executables or DSOs use dynamic tags
// instead.
void Writer::addRelIpltSymbols() {
  if (ctx.arg.isPic)
    return;

  // __rela_iplt_{start,end} are initially defined relative to dummy section 0.
  // We'll override ctx.out.elfHeader with relaDyn later when we are sure that
  // .rela.dyn will be present in the output.
  std::string name = ctx.arg.isRela ? "__rela_iplt_start" : "__rel_iplt_start";
  ctx.sym.relaIpltStart =
      addOptionalRegular(ctx, name, ctx.out.elfHeader.get(), 0, STV_HIDDEN);
  name.replace(name.size() - 5, 5, "end");
  ctx.sym.relaIpltEnd =
      addOptionalRegular(ctx, name, ctx.out.elfHeader.get(), 0, STV_HIDDEN);
}

static bool updateRelIpltSymbols(Ctx &ctx) {
  if (ctx.sym.relaIpltStart) {
    auto &dyn = getIRelativeSection(ctx);
    if (dyn.isNeeded()) {
      InputSection *oldSec = ctx.sym.relaIpltEnd->section;
      uint64_t oldVal = ctx.sym.relaIpltEnd->value;
      ctx.sym.relaIpltStart->section = &dyn;
      ctx.sym.relaIpltEnd->section = &dyn;
      ctx.sym.relaIpltEnd->value = dyn.getSize();
      return (oldSec != ctx.sym.relaIpltEnd->section ||
              oldVal != ctx.sym.relaIpltEnd->value);
    }
  }
  return false;
}

// This function generates assignments for predefined symbols (e.g. _end or
// _etext) and inserts them into the commands sequence to be processed at the
// appropriate time. This ensures that the value is going to be correct by the
// time any references to these symbols are processed and is equivalent to
// defining these symbols explicitly in the linker script.
void Writer::setReservedSymbolSections() {
  if (ctx.sym.globalOffsetTable) {
    // The _GLOBAL_OFFSET_TABLE_ symbol is defined by target convention usually
    // to the start of the .got or .got.plt section.
    InputSection *sec = ctx.in.gotPlt.get();
    if (!ctx.target->gotBaseSymInGotPlt) {
      sec = ctx.in.mipsGot.get();
      if (!sec)
        sec = ctx.in.got.get();
    }
    ctx.sym.globalOffsetTable->section = sec;
  }

  // .rela_iplt_{start,end} mark the start and the end of the section containing
  // IRELATIVE relocations.
  (void)updateRelIpltSymbols(ctx);

  PhdrEntry *last = nullptr;
  OutputSection *lastRO = nullptr;
  auto isLarge = [&ctx = ctx](OutputSection *osec) {
    return ctx.arg.emachine == EM_X86_64 && osec->flags & SHF_X86_64_LARGE;
  };
  for (auto &p : ctx.phdrs)
    if (p->p_type == PT_LOAD)
      last = p.get();
  for (OutputSection *os : ctx.outputSections)
    if (os->ptLoad && !(os->ptLoad->p_flags & PF_W) && !isLarge(os))
      lastRO = os;

  if (lastRO) {
    // _etext is the first location after the last non-large section in a
    // read-only loadable segment. .text and .ltext may share a segment.
    if (ctx.sym.etext1)
      ctx.sym.etext1->section = &lastRO->anchor;
    if (ctx.sym.etext2)
      ctx.sym.etext2->section = &lastRO->anchor;
  }

  if (last) {
    // _edata points to the end of the last non-large mapped initialized
    // section.
    InputSection *edata = nullptr;
    for (OutputSection *os : ctx.outputSections) {
      if (os->type != SHT_NOBITS && !isLarge(os))
        edata = &os->anchor;
      if (os == last->lastSec)
        break;
    }

    if (ctx.sym.edata1)
      ctx.sym.edata1->section = edata;
    if (ctx.sym.edata2)
      ctx.sym.edata2->section = edata;

    // _end is the first location after the uninitialized data region.
    if (ctx.sym.end1)
      ctx.sym.end1->section = &last->lastSec->anchor;
    if (ctx.sym.end2)
      ctx.sym.end2->section = &last->lastSec->anchor;
  }

  if (ctx.sym.bss) {
    // On RISC-V, set __bss_start to the start of .sbss if present.
    OutputSection *sbss =
        ctx.arg.emachine == EM_RISCV ? findSection(ctx, ".sbss") : nullptr;
    OutputSection *bss = sbss ? sbss : findSection(ctx, ".bss");
    ctx.sym.bss->section = bss ? &bss->anchor : nullptr;
  }

  // IA-16 __DGROUP__: point at the first data section (.rodata, .data, or
  // .bss — whichever comes first).  For tiny model all sections share one
  // segment so the value ends up being the same as the code base; for small
  // model the CRT0 loads this into DS.
  if (ctx.sym.ia16Dgroup && !ctx.arg.oFormatMZ) {
    OutputSection *dgroup = findSection(ctx, ".data");
    if (!dgroup)
      dgroup = findSection(ctx, ".rodata");
    if (!dgroup)
      dgroup = findSection(ctx, ".bss");
    if (dgroup)
      ctx.sym.ia16Dgroup->section = &dgroup->anchor;
  }

  // Setup MIPS _gp_disp/__gnu_local_gp symbols which should
  // be equal to the _gp symbol's value.
  if (ctx.sym.mipsGp) {
    // Find GP-relative section with the lowest address
    // and use this address to calculate default _gp value.
    for (OutputSection *os : ctx.outputSections) {
      if (os->flags & SHF_MIPS_GPREL) {
        ctx.sym.mipsGp->section = &os->anchor;
        ctx.sym.mipsGp->value = 0x7ff0;
        break;
      }
    }
  }
}

// We want to find how similar two ranks are.
// The more branches in getSectionRank that match, the more similar they are.
// Since each branch corresponds to a bit flag, we can just use
// countLeadingZeros. A section in an OVERLAY is not an anchor, so that orphan
// sections are not placed inside the OVERLAY.
static int getRankProximity(OutputSection *a, SectionCommand *b) {
  auto *osd = dyn_cast<OutputDesc>(b);
  return (osd && osd->osec.hasInputSections && !osd->osec.inOverlay)
             ? llvm::countl_zero(a->sortRank ^ osd->osec.sortRank)
             : -1;
}

// When placing orphan sections, we want to place them after symbol assignments
// so that an orphan after
//   begin_foo = .;
//   foo : { *(foo) }
//   end_foo = .;
// doesn't break the intended meaning of the begin/end symbols.
// We don't want to go over sections since findOrphanPos is the
// one in charge of deciding the order of the sections.
// We don't want to go over changes to '.', since doing so in
//  rx_sec : { *(rx_sec) }
//  . = ALIGN(0x1000);
//  /* The RW PT_LOAD starts here*/
//  rw_sec : { *(rw_sec) }
// would mean that the RW PT_LOAD would become unaligned.
static bool shouldSkip(SectionCommand *cmd) {
  if (auto *assign = dyn_cast<SymbolAssignment>(cmd))
    return assign->name != ".";
  return false;
}

// We want to place orphan sections so that they share as much
// characteristics with their neighbors as possible. For example, if
// both are rw, or both are tls.
static SmallVectorImpl<SectionCommand *>::iterator
findOrphanPos(Ctx &ctx, SmallVectorImpl<SectionCommand *>::iterator b,
              SmallVectorImpl<SectionCommand *>::iterator e) {
  // Place non-alloc orphan sections at the end. This matches how we assign file
  // offsets to non-alloc sections.
  OutputSection *sec = &cast<OutputDesc>(*e)->osec;
  if (!(sec->flags & SHF_ALLOC))
    return e;

  // As a special case, place .relro_padding before the SymbolAssignment using
  // DATA_SEGMENT_RELRO_END, if present.
  if (ctx.in.relroPadding && sec == ctx.in.relroPadding->getParent()) {
    auto i = std::find_if(b, e, [=](SectionCommand *a) {
      if (auto *assign = dyn_cast<SymbolAssignment>(a))
        return assign->dataSegmentRelroEnd;
      return false;
    });
    if (i != e)
      return i;
  }

  // Find the most similar output section as the anchor. Rank Proximity is a
  // value in the range [-1, 32] where [0, 32] indicates potential anchors (0:
  // least similar; 32: identical). -1 means not an anchor.
  //
  // In the event of proximity ties, we select the first or last section
  // depending on whether the orphan's rank is smaller.
  int maxP = 0;
  auto i = e;
  for (auto j = b; j != e; ++j) {
    int p = getRankProximity(sec, *j);
    if (p > maxP ||
        (p == maxP && cast<OutputDesc>(*j)->osec.sortRank <= sec->sortRank)) {
      maxP = p;
      i = j;
    }
  }
  if (i == e)
    return e;

  auto isOutputSecWithInputSections = [](SectionCommand *cmd) {
    auto *osd = dyn_cast<OutputDesc>(cmd);
    return osd && osd->osec.hasInputSections;
  };

  // Then, scan backward or forward through the script for a suitable insertion
  // point. If i's rank is larger, the orphan section can be placed before i.
  //
  // However, don't do this if custom program headers are defined. Otherwise,
  // adding the orphan to a previous segment can change its flags, for example,
  // making a read-only segment writable. If memory regions are defined, an
  // orphan section should continue the same region as the found section to
  // better resemble the behavior of GNU ld.
  bool mustAfter =
      ctx.script->hasPhdrsCommands() || !ctx.script->memoryRegions.empty();
  if (cast<OutputDesc>(*i)->osec.sortRank <= sec->sortRank || mustAfter) {
    for (auto j = ++i; j != e; ++j) {
      if (!isOutputSecWithInputSections(*j))
        continue;
      if (getRankProximity(sec, *j) != maxP)
        break;
      i = j + 1;
    }
  } else {
    for (; i != b; --i)
      if (isOutputSecWithInputSections(i[-1]))
        break;
    // Move past the rest of an OVERLAY, including its trailing dot assignment.
    for (; i != b; ++i) {
      auto *osd = dyn_cast<OutputDesc>(i[-1]);
      if (!osd || !osd->osec.inOverlay)
        break;
    }
  }

  // As a special case, if the orphan section is the last section, put
  // it at the very end, past any other commands.
  // This matches bfd's behavior and is convenient when the linker script fully
  // specifies the start of the file, but doesn't care about the end (the non
  // alloc sections for example).
  if (std::none_of(i, e, isOutputSecWithInputSections))
    return e;

  while (i != e && shouldSkip(*i))
    ++i;
  return i;
}

// Adds random priorities to sections not already in the map.
static void maybeShuffle(Ctx &ctx, DenseMap<const InputSection *, int> &order) {
  if (ctx.arg.shuffleSections.empty())
    return;

  SmallVector<InputSection *, 0> matched, sections = ctx.inputSections;
  matched.reserve(sections.size());
  for (const auto &patAndSeed : ctx.arg.shuffleSections) {
    matched.clear();
    for (InputSection *sec : sections)
      if (patAndSeed.first.match(sec->name()))
        matched.push_back(sec);
    const uint32_t seed = patAndSeed.second;
    if (seed == UINT32_MAX) {
      // If --shuffle-sections <section-glob>=-1, reverse the section order. The
      // section order is stable even if the number of sections changes. This is
      // useful to catch issues like static initialization order fiasco
      // reliably.
      std::reverse(matched.begin(), matched.end());
    } else {
#if defined(LLVM_ON_DOS) || defined(LLVM_ENABLE_LEGACY_WIN32)
      std::mt19937 g(seed ? seed : sys::Process::GetRandomNumber());
#else
      std::mt19937 g(seed ? seed : std::random_device()());
#endif
      llvm::shuffle(matched.begin(), matched.end(), g);
    }
    size_t i = 0;
    for (InputSection *&sec : sections)
      if (patAndSeed.first.match(sec->name()))
        sec = matched[i++];
  }

  // Existing priorities are < 0, so use priorities >= 0 for the missing
  // sections.
  int prio = 0;
  for (InputSection *sec : sections) {
    if (order.try_emplace(sec, prio).second)
      ++prio;
  }
}

// Return section order within an InputSectionDescription.
// If both --symbol-ordering-file and call graph profile are present, the order
// file takes precedence, but the call graph profile is still used for symbols
// that don't appear in the order file.
static DenseMap<const InputSection *, int> buildSectionOrder(Ctx &ctx) {
  DenseMap<const InputSection *, int> sectionOrder;
  if (ctx.arg.bpStartupFunctionSort || ctx.arg.bpFunctionOrderForCompression ||
      ctx.arg.bpDataOrderForCompression ||
      !ctx.arg.bpCompressionSortSpecs.empty()) {
    TimeTraceScope timeScope("Balanced Partitioning Section Orderer");
    sectionOrder = runBalancedPartitioning(
        ctx, ctx.arg.bpStartupFunctionSort ? ctx.arg.irpgoProfilePath : "",
        ctx.arg.bpCompressionSortSpecs, ctx.arg.bpFunctionOrderForCompression,
        ctx.arg.bpDataOrderForCompression,
        ctx.arg.bpCompressionSortStartupFunctions,
        ctx.arg.bpVerboseSectionOrderer);
  } else if (!ctx.arg.callGraphProfile.empty()) {
    sectionOrder = computeCallGraphProfileOrder(ctx);
  }

  if (ctx.arg.symbolOrderingFile.empty())
    return sectionOrder;

  struct SymbolOrderEntry {
    int priority;
    bool present;
  };

  // Build a map from symbols to their priorities. Symbols that didn't
  // appear in the symbol ordering file have the lowest priority 0.
  // All explicitly mentioned symbols have negative (higher) priorities.
  DenseMap<CachedHashStringRef, SymbolOrderEntry> symbolOrder;
  int priority = -sectionOrder.size() - ctx.arg.symbolOrderingFile.size();
  for (StringRef s : ctx.arg.symbolOrderingFile)
    symbolOrder.insert({CachedHashStringRef(s), {priority++, false}});

  // We want both global and local symbols. We get the global ones from the
  // symbol table (in chunks) and iterate the object files for the local ones.
  // Looking up every symbol in symbolOrder is expensive, so do lookups in
  // parallel and then process the matches serially.
  using Matches = SmallVector<std::pair<Symbol *, SymbolOrderEntry *>, 0>;
  std::vector<std::pair<ArrayRef<Symbol *>, Matches>> work;
  const size_t chunkSize = 4096;
  for (ArrayRef<Symbol *> syms = ctx.symtab->getSymbols(); !syms.empty();
       syms = syms.drop_front(std::min(chunkSize, syms.size())))
    work.emplace_back(syms.take_front(chunkSize), Matches());
  for (ELFFileBase *file : ctx.objectFiles)
    work.emplace_back(file->getLocalSymbols(), Matches());

  // The symbol table chunks from the getSymbols() loop above contain most of
  // the work in the first few items. Use parallelForEachFineGrained() to
  // split them over more than one or two threads.
  parallelForEachFineGrained(work, [&](auto &pair) {
    auto &[syms, matches] = pair;
    for (Symbol *sym : syms) {
      auto it = symbolOrder.find(CachedHashStringRef(sym->getName()));
      if (it != symbolOrder.end())
        matches.emplace_back(sym, &it->second);
    }
  });

  for (const auto &[syms, matches] : work) {
    for (auto [sym, ent] : matches) {
      ent->present = true;

      maybeWarnUnorderableSymbol(ctx, sym);

      if (auto *d = dyn_cast<Defined>(sym)) {
        if (auto *sec = d->section) {
          int &priority = sectionOrder[sec];
          priority = std::min(priority, ent->priority);
        }
      }
    }
  }

  if (ctx.arg.warnSymbolOrdering)
    for (auto orderEntry : symbolOrder)
      if (!orderEntry.second.present)
        Warn(ctx) << "symbol ordering file: no such symbol: "
                  << orderEntry.first.val();

  return sectionOrder;
}

// Sorts the sections in ISD according to the provided section order.
static void
sortISDBySectionOrder(Ctx &ctx, InputSectionDescription *isd,
                      const DenseMap<const InputSection *, int> &order,
                      bool executableOutputSection) {
  SmallVector<InputSection *, 0> unorderedSections;
  SmallVector<std::pair<InputSection *, int>, 0> orderedSections;
  uint64_t unorderedSize = 0;
  uint64_t totalSize = 0;

  for (InputSection *isec : isd->sections) {
    if (executableOutputSection)
      totalSize += isec->getSize();
    auto i = order.find(isec);
    if (i == order.end()) {
      unorderedSections.push_back(isec);
      unorderedSize += isec->getSize();
      continue;
    }
    orderedSections.push_back({isec, i->second});
  }
  llvm::sort(orderedSections, llvm::less_second());

  // Find an insertion point for the ordered section list in the unordered
  // section list. On targets with limited-range branches, this is the mid-point
  // of the unordered section list. This decreases the likelihood that a range
  // extension thunk will be needed to enter or exit the ordered region. If the
  // ordered section list is a list of hot functions, we can generally expect
  // the ordered functions to be called more often than the unordered functions,
  // making it more likely that any particular call will be within range, and
  // therefore reducing the number of thunks required.
  //
  // For example, imagine that you have 8MB of hot code and 32MB of cold code.
  // If the layout is:
  //
  // 8MB hot
  // 32MB cold
  //
  // only the first 8-16MB of the cold code (depending on which hot function it
  // is actually calling) can call the hot code without a range extension thunk.
  // However, if we use this layout:
  //
  // 16MB cold
  // 8MB hot
  // 16MB cold
  //
  // both the last 8-16MB of the first block of cold code and the first 8-16MB
  // of the second block of cold code can call the hot code without a thunk. So
  // we effectively double the amount of code that could potentially call into
  // the hot code without a thunk.
  //
  // The above is not necessary if total size of input sections in this "isd"
  // is small. Note that we assume all input sections are executable if the
  // output section is executable (which is not always true but supposed to
  // cover most cases).
  size_t insPt = 0;
  if (executableOutputSection && !orderedSections.empty() &&
      ctx.target->getThunkSectionSpacing() &&
      totalSize >= ctx.target->getThunkSectionSpacing()) {
    uint64_t unorderedPos = 0;
    for (; insPt != unorderedSections.size(); ++insPt) {
      unorderedPos += unorderedSections[insPt]->getSize();
      if (unorderedPos > unorderedSize / 2)
        break;
    }
  }

  isd->sections.clear();
  for (InputSection *isec : ArrayRef(unorderedSections).slice(0, insPt))
    isd->sections.push_back(isec);
  for (std::pair<InputSection *, int> p : orderedSections)
    isd->sections.push_back(p.first);
  for (InputSection *isec : ArrayRef(unorderedSections).slice(insPt))
    isd->sections.push_back(isec);
}

static void sortSection(Ctx &ctx, OutputSection &osec,
                        const DenseMap<const InputSection *, int> &order) {
  StringRef name = osec.name;

  // Never sort these.
  if (name == ".init" || name == ".fini")
    return;

  // Sort input sections by priority using the list provided by
  // --symbol-ordering-file or --shuffle-sections=. This is a least significant
  // digit radix sort. The sections may be sorted stably again by a more
  // significant key.
  if (!order.empty())
    for (SectionCommand *b : osec.commands)
      if (auto *isd = dyn_cast<InputSectionDescription>(b))
        sortISDBySectionOrder(ctx, isd, order, osec.flags & SHF_EXECINSTR);

  if (ctx.script->hasSectionsCommand)
    return;

  if (name == ".init_array" || name == ".fini_array") {
    osec.sortInitFini();
  } else if (name == ".ctors" || name == ".dtors") {
    osec.sortCtorsDtors();
  } else if (ctx.arg.emachine == EM_PPC64 && name == ".toc") {
    // .toc is allocated just after .got and is accessed using GOT-relative
    // relocations. Object files compiled with small code model have an
    // addressable range of [.got, .got + 0xFFFC] for GOT-relative relocations.
    // To reduce the risk of relocation overflow, .toc contents are sorted so
    // that sections having smaller relocation offsets are at beginning of .toc
    assert(osec.commands.size() == 1);
    auto *isd = cast<InputSectionDescription>(osec.commands[0]);
    llvm::stable_sort(isd->sections,
                      [](const InputSection *a, const InputSection *b) -> bool {
                        return a->file->ppc64SmallCodeModelTocRelocs &&
                               !b->file->ppc64SmallCodeModelTocRelocs;
                      });
  }
}

// Sort sections within each InputSectionDescription.
void Writer::sortInputSections() {
  // Assign negative priorities.
  DenseMap<const InputSection *, int> order = buildSectionOrder(ctx);
  // Assign non-negative priorities due to --shuffle-sections.
  maybeShuffle(ctx, order);
  for (SectionCommand *cmd : ctx.script->sectionCommands)
    if (auto *osd = dyn_cast<OutputDesc>(cmd))
      sortSection(ctx, osd->osec, order);
}

void Writer::sortSections() {
  llvm::TimeTraceScope timeScope("Sort sections");

  // Don't sort if using -r. It is not necessary and we want to preserve the
  // relative order for SHF_LINK_ORDER sections.
  if (ctx.arg.relocatable) {
    ctx.script->adjustOutputSections();
    return;
  }

  sortInputSections();

  for (SectionCommand *cmd : ctx.script->sectionCommands)
    if (auto *osd = dyn_cast<OutputDesc>(cmd))
      osd->osec.sortRank = getSectionRank(ctx, osd->osec);
  if (!ctx.script->hasSectionsCommand) {
    // OutputDescs are mostly contiguous, but may be interleaved with
    // SymbolAssignments in the presence of INSERT commands.
    auto mid = std::stable_partition(
        ctx.script->sectionCommands.begin(), ctx.script->sectionCommands.end(),
        [](SectionCommand *cmd) { return isa<OutputDesc>(cmd); });
    std::stable_sort(
        ctx.script->sectionCommands.begin(), mid,
        [&ctx = ctx](auto *l, auto *r) { return compareSections(ctx, l, r); });
  }

  // Process INSERT commands and update output section attributes. From this
  // point onwards the order of script->sectionCommands is fixed.
  ctx.script->processInsertCommands();
  ctx.script->adjustOutputSections();

  if (ctx.script->hasSectionsCommand)
    sortOrphanSections();

  ctx.script->adjustSectionsAfterSorting();
}

void Writer::sortOrphanSections() {
  // Orphan sections are sections present in the input files which are
  // not explicitly placed into the output file by the linker script.
  //
  // The sections in the linker script are already in the correct
  // order. We have to figuere out where to insert the orphan
  // sections.
  //
  // The order of the sections in the script is arbitrary and may not agree with
  // compareSections. This means that we cannot easily define a strict weak
  // ordering. To see why, consider a comparison of a section in the script and
  // one not in the script. We have a two simple options:
  // * Make them equivalent (a is not less than b, and b is not less than a).
  //   The problem is then that equivalence has to be transitive and we can
  //   have sections a, b and c with only b in a script and a less than c
  //   which breaks this property.
  // * Use compareSectionsNonScript. Given that the script order doesn't have
  //   to match, we can end up with sections a, b, c, d where b and c are in the
  //   script and c is compareSectionsNonScript less than b. In which case d
  //   can be equivalent to c, a to b and d < a. As a concrete example:
  //   .a (rx) # not in script
  //   .b (rx) # in script
  //   .c (ro) # in script
  //   .d (ro) # not in script
  //
  // The way we define an order then is:
  // *  Sort only the orphan sections. They are in the end right now.
  // *  Move each orphan section to its preferred position. We try
  //    to put each section in the last position where it can share
  //    a PT_LOAD.
  //
  // There is some ambiguity as to where exactly a new entry should be
  // inserted, because Commands contains not only output section
  // commands but also other types of commands such as symbol assignment
  // expressions. There's no correct answer here due to the lack of the
  // formal specification of the linker script. We use heuristics to
  // determine whether a new output command should be added before or
  // after another commands. For the details, look at shouldSkip
  // function.

  auto i = ctx.script->sectionCommands.begin();
  auto e = ctx.script->sectionCommands.end();
  auto nonScriptI = std::find_if(i, e, [](SectionCommand *cmd) {
    if (auto *osd = dyn_cast<OutputDesc>(cmd))
      return osd->osec.sectionIndex == UINT32_MAX;
    return false;
  });

  // Sort the orphan sections.
  std::stable_sort(nonScriptI, e, [&ctx = ctx](auto *l, auto *r) {
    return compareSections(ctx, l, r);
  });

  // As a horrible special case, skip the first . assignment if it is before any
  // section. We do this because it is common to set a load address by starting
  // the script with ". = 0xabcd" and the expectation is that every section is
  // after that.
  auto firstSectionOrDotAssignment =
      std::find_if(i, e, [](SectionCommand *cmd) { return !shouldSkip(cmd); });
  if (firstSectionOrDotAssignment != e &&
      isa<SymbolAssignment>(**firstSectionOrDotAssignment))
    ++firstSectionOrDotAssignment;
  i = firstSectionOrDotAssignment;

  while (nonScriptI != e) {
    auto pos = findOrphanPos(ctx, i, nonScriptI);
    OutputSection *orphan = &cast<OutputDesc>(*nonScriptI)->osec;

    // As an optimization, find all sections with the same sort rank
    // and insert them with one rotate.
    unsigned rank = orphan->sortRank;
    auto end = std::find_if(nonScriptI + 1, e, [=](SectionCommand *cmd) {
      return cast<OutputDesc>(cmd)->osec.sortRank != rank;
    });
    std::rotate(pos, nonScriptI, end);
    nonScriptI = end;
  }
}

static bool compareByFilePosition(InputSection *a, InputSection *b) {
  InputSection *la = a->flags & SHF_LINK_ORDER ? a->getLinkOrderDep() : nullptr;
  InputSection *lb = b->flags & SHF_LINK_ORDER ? b->getLinkOrderDep() : nullptr;
  // SHF_LINK_ORDER sections with non-zero sh_link are ordered before
  // non-SHF_LINK_ORDER sections and SHF_LINK_ORDER sections with zero sh_link.
  if (!la || !lb)
    return la && !lb;
  OutputSection *aOut = la->getParent();
  OutputSection *bOut = lb->getParent();

  if (aOut == bOut)
    return la->outSecOff < lb->outSecOff;
  if (aOut->addr == bOut->addr)
    return aOut->sectionIndex < bOut->sectionIndex;
  return aOut->addr < bOut->addr;
}

void Writer::resolveShfLinkOrder() {
  llvm::TimeTraceScope timeScope("Resolve SHF_LINK_ORDER");
  for (OutputSection *sec : ctx.outputSections) {
    if (!(sec->flags & SHF_LINK_ORDER))
      continue;

    // The ARM.exidx section use SHF_LINK_ORDER, but we have consolidated
    // this processing inside the ARMExidxsyntheticsection::finalizeContents().
    if (!ctx.arg.relocatable && ctx.arg.emachine == EM_ARM &&
        sec->type == SHT_ARM_EXIDX)
      continue;

    // Link order may be distributed across several InputSectionDescriptions.
    // Sorting is performed separately.
    SmallVector<InputSection **, 0> scriptSections;
    SmallVector<InputSection *, 0> sections;
    for (SectionCommand *cmd : sec->commands) {
      auto *isd = dyn_cast<InputSectionDescription>(cmd);
      if (!isd)
        continue;
      bool hasLinkOrder = false;
      scriptSections.clear();
      sections.clear();
      for (InputSection *&isec : isd->sections) {
        if (isec->flags & SHF_LINK_ORDER) {
          InputSection *link = isec->getLinkOrderDep();
          if (link && !link->getParent())
            ErrAlways(ctx) << isec << ": sh_link points to discarded section "
                           << link;
          hasLinkOrder = true;
        }
        scriptSections.push_back(&isec);
        sections.push_back(isec);
      }
      if (hasLinkOrder && errCount(ctx) == 0) {
        llvm::stable_sort(sections, compareByFilePosition);
        for (int i = 0, n = sections.size(); i != n; ++i)
          *scriptSections[i] = sections[i];
      }
    }
  }
}

static void finalizeSynthetic(Ctx &ctx, SyntheticSection *sec) {
  if (sec && sec->isNeeded() && sec->getParent()) {
    llvm::TimeTraceScope timeScope("Finalize synthetic sections", sec->name());
    sec->finalizeContents();
  }
}

static bool canInsertPadding(OutputSection *sec) {
  StringRef s = sec->name;
  return s == ".bss" || s == ".data" || s == ".data.rel.ro" || s == ".lbss" ||
         s == ".ldata" || s == ".lrodata" || s == ".ltext" || s == ".rodata" ||
         s.starts_with(".text");
}

static void randomizeSectionPadding(Ctx &ctx) {
  std::mt19937 g(*ctx.arg.randomizeSectionPadding);
  PhdrEntry *curPtLoad = nullptr;
  for (OutputSection *os : ctx.outputSections) {
    if (!canInsertPadding(os))
      continue;
    for (SectionCommand *bc : os->commands) {
      if (auto *isd = dyn_cast<InputSectionDescription>(bc)) {
        SmallVector<InputSection *, 0> tmp;
        if (os->ptLoad != curPtLoad) {
          tmp.push_back(
              make<PaddingSection>(ctx, g() % ctx.arg.maxPageSize, os));
          curPtLoad = os->ptLoad;
        }
        for (InputSection *isec : isd->sections) {
          // Probability of inserting padding is 1 in 16.
          if (g() % 16 == 0)
            tmp.push_back(make<PaddingSection>(ctx, isec->addralign(), os));
          tmp.push_back(isec);
        }
        isd->sections = std::move(tmp);
      }
    }
  }
}

static std::optional<uint64_t> getMZDataSegmentOrigin(Ctx &ctx);

static bool updateMZDataSegmentSymbol(Ctx &ctx) {
  if (!ctx.arg.oFormatMZ || !ctx.sym.ia16Dgroup ||
      ctx.sym.ia16Dgroup->scriptDefined)
    return false;
  std::optional<uint64_t> origin = getMZDataSegmentOrigin(ctx);
  if (!origin)
    return false;
  Defined &sym = *ctx.sym.ia16Dgroup;
  bool changed = sym.section || sym.value != *origin;
  sym.section = nullptr;
  sym.value = *origin;
  return changed;
}

// We need to generate and finalize the content that depends on the address of
// InputSections. As the generation of the content may also alter InputSection
// addresses we must converge to a fixed point. We do that here. See the comment
// in Writer::finalizeSections().
void Writer::finalizeAddressDependentContent() {
  llvm::TimeTraceScope timeScope("Finalize address dependent content");
  AArch64Err843419Patcher a64p(ctx);
  ARMErr657417Patcher a32p(ctx);

  // Transforms that move input sections without reading addresses go here.
  // After the first assignAddresses, only the loop below may change layout.
  if (ctx.arg.randomizeSectionPadding)
    randomizeSectionPadding(ctx);
  if (ctx.arg.branchToBranch)
    ctx.target->relaxCFIJumpTables();
  ctx.script->assignAddresses();

  // .ARM.exidx and SHF_LINK_ORDER do not require precise addresses, but they
  // do require the relative addresses of OutputSections because linker scripts
  // can assign Virtual Addresses to OutputSections that are not monotonically
  // increasing. Anything here must be repeatable, since spilling may change
  // section order.
  const auto finalizeOrderDependentContent = [this] {
    finalizeSynthetic(ctx, ctx.in.armExidx.get());
    resolveShfLinkOrder();
  };
  finalizeOrderDependentContent();

  // Iterate until a fixed point is reached, skipping relocatable links since
  // the final addresses are unavailable.
  uint32_t pass = 0, assignPasses = 0;
  while (!ctx.arg.relocatable) {
    bool changed = ctx.target->needsThunks
                       ? tc.createThunks(pass, ctx.outputSections)
                       : ctx.target->relaxOnce(pass);
    bool spilled = ctx.script->spillSections();
    changed |= spilled;
    ++pass;

    // With Thunk Size much smaller than branch range we expect to
    // converge quickly; if we get to 30 something has gone wrong.
    if (changed && pass >= 30) {
      Err(ctx) << "address assignment did not converge";
      break;
    }

    if (ctx.arg.fixCortexA53Errata843419) {
      if (changed)
        ctx.script->assignAddresses();
      changed |= a64p.createFixes();
    }
    if (ctx.arg.fixCortexA8) {
      if (changed)
        ctx.script->assignAddresses();
      changed |= a32p.createFixes();
    }

    finalizeSynthetic(ctx, ctx.in.got.get());
    if (ctx.in.mipsGot)
      ctx.in.mipsGot->updateAllocSize(ctx);

    // The R_AARCH64_AUTH_RELATIVE has a smaller addend field as bits [63:32]
    // encode the signing schema. We've put relocations in .relr.auth.dyn
    // during RelocationScanner::processAux, but the target VA for some of
    // them might be wider than 32 bits. We can only know the final VA at this
    // point, so move relocations with large values from .relr.auth.dyn to
    // .rela.dyn. See also AArch64::relocate.
    if (ctx.in.relrAuthDyn) {
      auto it = llvm::remove_if(
          ctx.in.relrAuthDyn->relocs, [this](const RelativeReloc &elem) {
            Relocation &reloc = elem.inputSec->relocs()[elem.relocIdx];
            if (isInt<32>(reloc.sym->getVA(ctx, reloc.addend)))
              return false;
            reloc.expr = R_NONE;
            ctx.in.relaDyn->addReloc({R_AARCH64_AUTH_RELATIVE, elem.inputSec,
                                      reloc.offset, false, *reloc.sym,
                                      reloc.addend, R_ABS});
            return true;
          });
      changed |= (it != ctx.in.relrAuthDyn->relocs.end());
      ctx.in.relrAuthDyn->relocs.erase(it, ctx.in.relrAuthDyn->relocs.end());
    }
    if (ctx.in.relaDyn)
      changed |= ctx.in.relaDyn->updateAllocSize(ctx);
    if (ctx.in.relrDyn)
      changed |= ctx.in.relrDyn->updateAllocSize(ctx);
    if (ctx.in.relrAuthDyn)
      changed |= ctx.in.relrAuthDyn->updateAllocSize(ctx);
    if (ctx.in.dynamic && ctx.in.dynamic->getParent()) {
      size_t oldSize = ctx.in.dynamic->getSize();
      finalizeSynthetic(ctx, ctx.in.dynamic.get());
      changed |= (oldSize != ctx.in.dynamic->getSize());
    }

    // .rela_iplt_{start,end} mark the start and the end of the section
    // containing IRELATIVE relocations. Update them on each iteration because
    // they might be affected by the above move of relocations from
    // .relr.auth.dyn to .rela.dyn.
    changed |= updateRelIpltSymbols(ctx);

    if (ctx.in.memtagGlobalDescriptors)
      changed |= ctx.in.memtagGlobalDescriptors->updateAllocSize(ctx);
    if (ctx.in.ehFrameHdr && ctx.in.ehFrameHdr->isNeeded())
      changed |= ctx.in.ehFrameHdr->updateAllocSize(ctx);

    std::pair<const OutputSection *, const Defined *> changes =
        ctx.script->assignAddresses();
    // The synthetic MZ DGROUP value is a physical segment origin, not a
    // near VMA. Include its changes in address convergence so linker-script
    // aliases and expressions see the final value as well as relocations.
    if (updateMZDataSegmentSymbol(ctx))
      changes.second = ctx.sym.ia16Dgroup;
    if (!changed) {
      // Some symbols may be dependent on section addresses. When we break the
      // loop, the symbol values are finalized because a previous
      // assignAddresses() finalized section addresses.
      if (!changes.first && !changes.second)
        break;
      if (++assignPasses == 5) {
        if (changes.first)
          Err(ctx) << "address (0x" << Twine::utohexstr(changes.first->addr)
                   << ") of section '" << changes.first->name
                   << "' does not converge";
        if (changes.second)
          Err(ctx) << "assignment to symbol " << changes.second
                   << " does not converge";
        break;
      }
    } else if (spilled) {
      // Spilling can change relative section order.
      finalizeOrderDependentContent();
    }
    // Break to avoid duplicate diagnostics from the loop.
    if (errCount(ctx))
      break;
  }
  if (!ctx.arg.relocatable)
    ctx.target->finalizeRelax(pass);

  if (ctx.arg.relocatable)
    for (OutputSection *sec : ctx.outputSections)
      sec->addr = 0;

  uint64_t imageBase = ctx.script->hasSectionsCommand || ctx.arg.relocatable
                           ? 0
                           : ctx.target->getImageBase();
  for (SectionCommand *cmd : ctx.script->sectionCommands) {
    auto *osd = dyn_cast<OutputDesc>(cmd);
    if (!osd)
      continue;
    OutputSection *osec = &osd->osec;
    // Error if the address is below the image base when SECTIONS is absent
    // (e.g. when -Ttext is specified and smaller than the default target image
    // base for no-pie).
    if (osec->addr < imageBase && (osec->flags & SHF_ALLOC)) {
      Err(ctx) << "section '" << osec->name << "' address (0x"
               << Twine::utohexstr(osec->addr)
               << ") is smaller than image base (0x"
               << Twine::utohexstr(imageBase) << "); specify --image-base";
    }

    // If addrExpr is set, the address may not be a multiple of the alignment.
    // Warn because this is error-prone.
    if (osec->addr % osec->addralign != 0)
      Warn(ctx) << "address (0x" << Twine::utohexstr(osec->addr)
                << ") of section " << osec->name
                << " is not a multiple of alignment (" << osec->addralign
                << ")";
  }

  // Sizes are no longer allowed to grow, so all allowable spills have been
  // taken. Remove any leftover potential spills.
  ctx.script->erasePotentialSpillSections();
}

// If Input Sections have been shrunk (basic block sections) then
// update symbol values and sizes associated with these sections.  With basic
// block sections, input sections can shrink when the jump instructions at
// the end of the section are relaxed.
static void fixSymbolsAfterShrinking(Ctx &ctx) {
  for (InputFile *File : ctx.objectFiles) {
    parallelForEach(File->getSymbols(), [&](Symbol *Sym) {
      auto *def = dyn_cast<Defined>(Sym);
      if (!def)
        return;

      // deleteFallThruJmpInsn sets nopFiller after dropping a 5-byte jmp.
      const InputSection *inputSec = def->section;
      if (!inputSec || !inputSec->nopFiller)
        return;

      const size_t bytesDropped = 5;
      const size_t NewSize = inputSec->size;
      const size_t OldSize = NewSize + bytesDropped;

      if (def->value > NewSize && def->value <= OldSize) {
        LLVM_DEBUG(llvm::dbgs() << "Moving symbol " << Sym->getName()
                                << " from " << def->value << " to "
                                << def->value - bytesDropped << " bytes\n");
        def->value -= bytesDropped;
        return;
      }

      if (def->value + def->size > NewSize && def->value <= OldSize &&
          def->value + def->size <= OldSize) {
        LLVM_DEBUG(llvm::dbgs() << "Shrinking symbol " << Sym->getName()
                                << " from " << def->size << " to "
                                << def->size - bytesDropped << " bytes\n");
        def->size -= bytesDropped;
      }
    });
  }
}

// If basic block sections exist, there are opportunities to delete fall thru
// jumps and shrink jump instructions after basic block reordering.  This
// relaxation pass does that.  It is only enabled when --optimize-bb-jumps
// option is used.
void Writer::optimizeBasicBlockJumps() {
  assert(ctx.arg.optimizeBBJumps);
  SmallVector<InputSection *, 0> storage;

  ctx.script->assignAddresses();
  // For every output section that has executable input sections, this
  // does the following:
  //   1. Deletes all direct jump instructions in input sections that
  //      jump to the following section as it is not required.
  //   2. If there are two consecutive jump instructions, it checks
  //      if they can be flipped and one can be deleted.
  for (OutputSection *osec : ctx.outputSections) {
    if (!(osec->flags & SHF_EXECINSTR))
      continue;
    ArrayRef<InputSection *> sections = getInputSections(*osec, storage);
    size_t numDeleted = 0;
    // Delete all fall through jump instructions.  Also, check if two
    // consecutive jump instructions can be flipped so that a fall
    // through jmp instruction can be deleted.
    for (size_t i = 0, e = sections.size(); i != e; ++i) {
      InputSection *next = i + 1 < sections.size() ? sections[i + 1] : nullptr;
      InputSection &sec = *sections[i];
      numDeleted += ctx.target->deleteFallThruJmpInsn(sec, next);
    }
    if (numDeleted > 0) {
      ctx.script->assignAddresses();
      LLVM_DEBUG(llvm::dbgs()
                 << "Removing " << numDeleted << " fall through jumps\n");
    }
  }

  fixSymbolsAfterShrinking(ctx);
}

// Sections that finalizeAddressDependentContent may add to.
static bool mayGrowLate(Ctx &ctx, SyntheticSection *sec) {
  // relaxOnce may add GOT entries that need relative relocations.
  if (ctx.arg.isPic && ctx.in.got && ctx.in.got->hasDeferredEntries &&
      sec == (ctx.in.relrDyn
                  ? static_cast<SyntheticSection *>(ctx.in.relrDyn.get())
                  : ctx.in.relaDyn.get()))
    return true;
  if (sec != ctx.in.relaDyn.get())
    return false;
  // Relocations may move here from .relr.auth.dyn.
  if (ctx.in.relrAuthDyn && ctx.in.relrAuthDyn->isNeeded())
    return true;
  // PPC64PILongBranchThunk adds a relative relocation for its .branch_lt entry.
  return ctx.in.ppc64LongBranchTarget && ctx.arg.picThunk;
}

// In order to allow users to manipulate linker-synthesized sections,
// we had to add synthetic sections to the input section list early,
// even before we make decisions whether they are needed. This allows
// users to write scripts like this: ".mygot : { .got }".
//
// Doing it has an unintended side effects. If it turns out that we
// don't need a .got (for example) at all because there's no
// relocation that needs a .got, we don't want to emit .got.
//
// To deal with the above problem, this function is called after
// scanRelocations is called to remove synthetic sections that turn
// out to be empty. It runs before finalizeAddressDependentContent, which may
// add to a section mayGrowLate reports.
static void removeUnusedSyntheticSections(Ctx &ctx) {
  // All input synthetic sections that can be empty are placed after
  // all regular ones. Reverse iterate to find the first synthetic section
  // after a non-synthetic one which will be our starting point.
  auto start =
      llvm::find_if(llvm::reverse(ctx.inputSections), [](InputSection *s) {
        return !isa<SyntheticSection>(s);
      }).base();

  // Remove unused synthetic sections from ctx.inputSections;
  DenseSet<InputSection *> unused;
  auto end =
      std::remove_if(start, ctx.inputSections.end(), [&](InputSection *s) {
        auto *sec = cast<SyntheticSection>(s);
        if ((sec->getParent() && sec->isNeeded()) || mayGrowLate(ctx, sec))
          return false;
        unused.insert(sec);
        // LinkerScript::discard clears the parent. Losing later additions to
        // such a section is intended.
        if (sec->getParent())
          ctx.removedSyntheticSections.push_back(sec);
        return true;
      });
  ctx.inputSections.erase(end, ctx.inputSections.end());

  // Remove unused synthetic sections from the corresponding input section
  // description and orphanSections.
  for (auto *sec : unused)
    if (OutputSection *osec = cast<SyntheticSection>(sec)->getParent())
      for (SectionCommand *cmd : osec->commands)
        if (auto *isd = dyn_cast<InputSectionDescription>(cmd))
          llvm::erase_if(isd->sections, [&](InputSection *isec) {
            return unused.contains(isec);
          });
  llvm::erase_if(ctx.script->orphanSections,
                 [&](const InputSection *sec) { return unused.contains(sec); });
}

// Create output section objects and add them to OutputSections.
void Writer::finalizeSections() {
  if (!ctx.arg.relocatable) {
    ctx.out.preinitArray = findSection(ctx, ".preinit_array");
    ctx.out.initArray = findSection(ctx, ".init_array");
    ctx.out.finiArray = findSection(ctx, ".fini_array");

    // The linker needs to define SECNAME_start, SECNAME_end and SECNAME_stop
    // symbols for sections, so that the runtime can get the start and end
    // addresses of each section by section name. Add such symbols.
    addStartEndSymbols();
    for (SectionCommand *cmd : ctx.script->sectionCommands)
      if (auto *osd = dyn_cast<OutputDesc>(cmd))
        addStartStopSymbols(osd->osec);

    // Add _DYNAMIC symbol. Unlike GNU gold, our _DYNAMIC symbol has no type.
    // It should be okay as no one seems to care about the type.
    // Even the author of gold doesn't remember why gold behaves that way.
    // https://sourceware.org/ml/binutils/2002-03/msg00360.html
    if (ctx.in.dynamic->parent) {
      Symbol *s = ctx.symtab->addSymbol(Defined{
          ctx.internalFile, "_DYNAMIC", STB_WEAK, STV_HIDDEN, STT_NOTYPE,
          /*value=*/0, /*size=*/0, ctx.in.dynamic.get()});
      s->isUsedInRegularObj = true;
    }

    // Define __rel[a]_iplt_{start,end} symbols if needed.
    addRelIpltSymbols();

    // RISC-V's gp can address +/- 2 KiB, set it to .sdata + 0x800. This symbol
    // should only be defined in an executable. If .sdata does not exist, its
    // value/section does not matter but it has to be relative, so set its
    // st_shndx arbitrarily to 1 (ctx.out.elfHeader).
    if (ctx.arg.emachine == EM_RISCV) {
      if (!ctx.arg.shared) {
        OutputSection *sec = findSection(ctx, ".sdata");
        addOptionalRegular(ctx, "__global_pointer$",
                           sec ? sec : ctx.out.elfHeader.get(), 0x800,
                           STV_DEFAULT);
        // Set riscvGlobalPointer to be used by the optional global pointer
        // relaxation.
        if (ctx.arg.relaxGP) {
          Symbol *s = ctx.symtab->find("__global_pointer$");
          if (s && s->isDefined())
            ctx.sym.riscvGlobalPointer = cast<Defined>(s);
        }
      }
    }

    if (ctx.arg.emachine == EM_386 || ctx.arg.emachine == EM_X86_64) {
      // On targets that support TLSDESC, _TLS_MODULE_BASE_ is defined in such a
      // way that:
      //
      // 1) Without relaxation: it produces a dynamic TLSDESC relocation that
      // computes 0.
      // 2) With LD->LE relaxation: _TLS_MODULE_BASE_@tpoff = 0 (lowest address
      // in the TLS block).
      //
      // 2) is special cased in @tpoff computation. To satisfy 1), we define it
      // as an absolute symbol of zero. This is different from GNU linkers which
      // define _TLS_MODULE_BASE_ relative to the first TLS section.
      Symbol *s = ctx.symtab->find("_TLS_MODULE_BASE_");
      if (s && s->isUndefined()) {
        s->resolve(ctx, Defined{ctx.internalFile, StringRef(), STB_GLOBAL,
                                STV_HIDDEN, STT_TLS, /*value=*/0, 0,
                                /*section=*/nullptr});
        ctx.sym.tlsModuleBase = cast<Defined>(s);
      }
    }

    // This responsible for splitting up .eh_frame section into
    // pieces. The relocation scan uses those pieces, so this has to be
    // earlier.
    {
      llvm::TimeTraceScope timeScope("Finalize .eh_frame");
      finalizeSynthetic(ctx, ctx.in.ehFrame.get());
    }
  }

  // If the previous code block defines any non-hidden symbols (e.g.
  // __global_pointer$), they may be exported.
  if (ctx.arg.exportDynamic)
    for (Symbol *sym : ctx.synthesizedSymbols)
      if (sym->computeBinding(ctx) != STB_LOCAL)
        sym->isExported = true;

  demoteSymbolsAndComputeIsPreemptible(ctx);

  demoteAndCopyLocalSymbols(ctx);

  if (ctx.arg.copyRelocs)
    addSectionSymbols();

  // Change values of linker-script-defined symbols from placeholders (assigned
  // by declareSymbols) to actual definitions.
  ctx.script->processSymbolAssignments();

  if (!ctx.arg.relocatable) {
    llvm::TimeTraceScope timeScope("Scan relocations");
    // Scan relocations. This must be done after every symbol is declared so
    // that we can correctly decide if a dynamic relocation is needed. This is
    // called after processSymbolAssignments() because it needs to know whether
    // a linker-script-defined symbol is absolute.
    scanRelocations(ctx);

    // Process symbols referenced by the embedded unoptimized part of dynamic
    // debugging. Report references to undefined symbols and ensure that
    // references to shared symbols have PLT/GOT entries as appropriate.
    if (ctx.hasDynDbg) {
      InputSection *unknownSec = make<InputSection>(
          ctx.internalFile, dynDbgSecName, 0, 0, 0, 0, ArrayRef<uint8_t>());
      for (Symbol *sym : ctx.symtab->getSymbols()) {
        if (!sym->isDynDbgRef)
          continue;

        if (sym->isUndefined()) {
          // Report against the referencing dynamic debugging section when the
          // symbol's file has one.
          auto *dbgObj = dyn_cast<ObjFile>(sym->file);
          InputSection *isec = dbgObj && dbgObj->dynDbgSec
                                   ? dbgObj->dynDbgSec.get()
                                   : unknownSec;
          maybeReportUndefined(ctx, cast<Undefined>(*sym), *isec, 0);
          continue;
        }

        // Ensure there are PLT/GOT entries for references to shared symbols.
        if (sym->isShared() && sym->isUsedInRegularObj && sym->dsoDefined) {
          if (sym->isFunc())
            sym->setFlags(NEEDS_PLT);
          else if (sym->isObject())
            sym->setFlags(NEEDS_GOT);
        }
      }
    }

    reportUndefinedSymbols(ctx);
    postScanRelocations(ctx);

    if (ctx.in.plt && ctx.in.plt->isNeeded())
      ctx.in.plt->addSymbols();
    if (ctx.in.iplt && ctx.in.iplt->isNeeded())
      ctx.in.iplt->addSymbols();

    if (ctx.arg.unresolvedSymbolsInShlib != UnresolvedPolicy::Ignore) {
      auto diag =
          ctx.arg.unresolvedSymbolsInShlib == UnresolvedPolicy::ReportError &&
                  !ctx.arg.noinhibitExec
              ? DiagLevel::Err
              : DiagLevel::Warn;
      // Error on undefined symbols in a shared object, if all of its DT_NEEDED
      // entries are seen. These cases would otherwise lead to runtime errors
      // reported by the dynamic linker.
      //
      // ld.bfd traces all DT_NEEDED to emulate the logic of the dynamic linker
      // to catch more cases. That is too much for us. Our approach resembles
      // the one used in ld.gold, achieves a good balance to be useful but not
      // too smart.
      //
      // If a DSO reference is resolved by a SharedSymbol, but the SharedSymbol
      // is overridden by a hidden visibility Defined (which is later discarded
      // due to GC), don't report the diagnostic. However, this may indicate an
      // unintended SharedSymbol.
      for (SharedFile *file : ctx.sharedFiles) {
        bool allNeededIsKnown =
            llvm::all_of(file->dtNeeded, [&](StringRef needed) {
              return ctx.symtab->soNames.contains(CachedHashStringRef(needed));
            });
        if (!allNeededIsKnown)
          continue;
        for (Symbol *sym : file->requiredSymbols) {
          if (sym->dsoDefined)
            continue;
          if (sym->isUndefined() && !sym->isWeak()) {
            ELFSyncStream(ctx, diag)
                << "undefined reference: " << sym << "\n>>> referenced by "
                << file << " (disallowed by --no-allow-shlib-undefined)";
          } else if (sym->isDefined() &&
                     sym->computeBinding(ctx) == STB_LOCAL) {
            ELFSyncStream(ctx, diag)
                << "non-exported symbol '" << sym << "' in '" << sym->file
                << "' is referenced by DSO '" << file << "'";
          }
        }
      }
    }
  }

  {
    llvm::TimeTraceScope timeScope("Add symbols to symtabs");
    if (ctx.in.symTab)
      ctx.in.symTab->markGlobalPart();
    // Now that we have defined all possible global symbols including linker-
    // synthesized ones. Visit all symbols to give the finishing touches.
    for (Symbol *sym : ctx.symtab->getSymbols()) {
      if (!sym->isUsedInRegularObj || !includeInSymtab(ctx, *sym))
        continue;
      if (!ctx.arg.relocatable)
        sym->binding = sym->computeBinding(ctx);
      if (ctx.in.symTab &&
          (!ctx.arg.retainSymbols || retainKeepsInSymtab(ctx, *sym)))
        ctx.in.symTab->addSymbol(sym);

      // computeBinding might localize a symbol that was considered exported
      // but then synthesized as hidden (e.g. _DYNAMIC).
      if ((sym->isExported || sym->isPreemptible) && !sym->isLocal()) {
        ctx.in.dynSymTab->addSymbol(sym);
        if (auto *file = dyn_cast<SharedFile>(sym->file))
          if (file->isNeeded && !sym->isUndefined())
            addVerneed(ctx, *sym);
      }
    }
    if (ctx.in.symTab && !ctx.arg.relocatable)
      ctx.in.symTab->maybeAddSttFile();
  }

  if (ctx.in.mipsGot)
    ctx.in.mipsGot->build();

  removeUnusedSyntheticSections(ctx);
  ctx.script->diagnoseOrphanHandling();
  ctx.script->diagnoseMissingSGSectionAddress();

  sortSections();

  // Create a list of OutputSections, assign sectionIndex, and populate
  // ctx.in.shStrTab. If -z nosectionheader is specified, drop non-ALLOC
  // sections.
  for (SectionCommand *cmd : ctx.script->sectionCommands)
    if (auto *osd = dyn_cast<OutputDesc>(cmd)) {
      OutputSection *osec = &osd->osec;
      if (!ctx.in.shStrTab && !(osec->flags & SHF_ALLOC))
        continue;
      ctx.outputSections.push_back(osec);
      osec->sectionIndex = ctx.outputSections.size();
      if (ctx.in.shStrTab)
        osec->shName = ctx.in.shStrTab->addString(osec->name);
    }

  // Prefer command line supplied address over other constraints.
  for (OutputSection *sec : ctx.outputSections) {
    auto i = ctx.arg.sectionStartMap.find(sec->name);
    if (i != ctx.arg.sectionStartMap.end())
      sec->addrExpr = [=] { return i->second; };
  }

  // This is a bit of a hack. A value of 0 means undef, so we set it
  // to 1 to make __ehdr_start defined. The section number is not
  // particularly relevant.
  ctx.out.elfHeader->sectionIndex = 1;
  ctx.out.elfHeader->size =
      ctx.arg.is64 ? sizeof(ELF64LE::Ehdr) : sizeof(ELF32LE::Ehdr);

  // Binary and relocatable output does not have PHDRS.
  // The headers have to be created before finalize as that can influence the
  // image base and the dynamic section on mips includes the image base.
  if (!ctx.arg.relocatable && !ctx.arg.oFormatBinary && !ctx.arg.oFormatMZ &&
      !ctx.arg.oFormatELKS && !ctx.arg.oFormatOMF && !ctx.arg.oFormatROM &&
      !ctx.arg.oFormatNE && !ctx.arg.oFormatLE) {
    ctx.phdrs = ctx.script->hasPhdrsCommands() ? ctx.script->createPhdrs()
                                               : createPhdrs();
    if (ctx.arg.emachine == EM_ARM) {
      // PT_ARM_EXIDX is the ARM EHABI equivalent of PT_GNU_EH_FRAME
      addPhdrForSection(SHT_ARM_EXIDX, PT_ARM_EXIDX, PF_R);
    }
    if (ctx.arg.emachine == EM_MIPS) {
      // Add separate segments for MIPS-specific sections.
      addPhdrForSection(SHT_MIPS_REGINFO, PT_MIPS_REGINFO, PF_R);
      addPhdrForSection(SHT_MIPS_OPTIONS, PT_MIPS_OPTIONS, PF_R);
      addPhdrForSection(SHT_MIPS_ABIFLAGS, PT_MIPS_ABIFLAGS, PF_R);
    }
    if (ctx.arg.emachine == EM_RISCV)
      addPhdrForSection(SHT_RISCV_ATTRIBUTES, PT_RISCV_ATTRIBUTES, PF_R);
    ctx.out.programHeaders->size =
        (ctx.arg.is64 ? sizeof(ELF64LE::Phdr) : sizeof(ELF32LE::Phdr)) *
        ctx.phdrs.size();

    // Find the TLS segment. This happens before the section layout loop so that
    // Android relocation packing can look up TLS symbol addresses.
    for (auto &p : ctx.phdrs)
      if (p->p_type == PT_TLS)
        ctx.tlsPhdr = p.get();
  }

  // Some symbols are defined in term of program headers. Now that we
  // have the headers, we can find out which sections they point to.
  setReservedSymbolSections();

  if (ctx.script->noCrossRefs.size()) {
    llvm::TimeTraceScope timeScope("Check NOCROSSREFS");
    checkNoCrossRefs(ctx);
  }

  {
    llvm::TimeTraceScope timeScope("Finalize synthetic sections");

    finalizeSynthetic(ctx, ctx.in.bss.get());
    finalizeSynthetic(ctx, ctx.in.bssRelRo.get());
    // adjustOutputSections may have dropped enough empty output sections for
    // isNeeded() to turn false after this section was kept by
    // removeUnusedSyntheticSections. Still set sh_link.
    if (auto shndx = ctx.in.symTabShndx.get(); shndx && shndx->getParent())
      shndx->finalizeContents();
    finalizeSynthetic(ctx, ctx.in.shStrTab.get());
    finalizeSynthetic(ctx, ctx.in.strTab.get());
    finalizeSynthetic(ctx, ctx.in.got.get());
    finalizeSynthetic(ctx, ctx.in.mipsGot.get());
    finalizeSynthetic(ctx, ctx.in.igotPlt.get());
    finalizeSynthetic(ctx, ctx.in.gotPlt.get());
    finalizeSynthetic(ctx, ctx.in.relaPlt.get());
    finalizeSynthetic(ctx, ctx.in.plt.get());
    finalizeSynthetic(ctx, ctx.in.iplt.get());
    finalizeSynthetic(ctx, ctx.in.ppc32Got2.get());

    // Dynamic section must be the last one in this list and dynamic
    // symbol table section (dynSymTab) must be the first one.
    finalizeSynthetic(ctx, ctx.in.relaDyn.get());
    finalizeSynthetic(ctx, ctx.in.relrDyn.get());
    finalizeSynthetic(ctx, ctx.in.relrAuthDyn.get());

    finalizeSynthetic(ctx, ctx.in.dynSymTab.get());
    finalizeSynthetic(ctx, ctx.in.gnuHashTab.get());
    finalizeSynthetic(ctx, ctx.in.hashTab.get());
    finalizeSynthetic(ctx, ctx.in.verDef.get());
    finalizeSynthetic(ctx, ctx.in.ehFrameHdr.get());
    finalizeSynthetic(ctx, ctx.in.verSym.get());
    finalizeSynthetic(ctx, ctx.in.verNeed.get());
    finalizeSynthetic(ctx, ctx.in.dynamic.get());
  }

  if (!ctx.script->hasSectionsCommand && !ctx.arg.relocatable)
    fixSectionAlignments();

  // This is used to:
  // 1) Create "thunks":
  //    Jump instructions in many ISAs have small displacements, and therefore
  //    they cannot jump to arbitrary addresses in memory. For example, RISC-V
  //    JAL instruction can target only +-1 MiB from PC. It is a linker's
  //    responsibility to create and insert small pieces of code between
  //    sections to extend the ranges if jump targets are out of range. Such
  //    code pieces are called "thunks".
  //
  //    We add thunks at this stage. We couldn't do this before this point
  //    because this is the earliest point where we know sizes of sections and
  //    their layouts (that are needed to determine if jump targets are in
  //    range).
  //
  // 2) Update the sections. We need to generate content that depends on the
  //    address of InputSections. For example, MIPS GOT section content or
  //    android packed relocations sections content.
  //
  // 3) Assign the final values for the linker script symbols. Linker scripts
  //    sometimes using forward symbol declarations. We want to set the correct
  //    values. They also might change after adding the thunks.
  finalizeAddressDependentContent();

  // A section dropped as unneeded must have stayed unneeded.
  assert(llvm::none_of(ctx.removedSyntheticSections,
                       [](SyntheticSection *sec) { return sec->isNeeded(); }));

  // All information needed for OutputSection part of Map file is available.
  if (errCount(ctx))
    return;

  {
    llvm::TimeTraceScope timeScope("Finalize synthetic sections");
    // finalizeAddressDependentContent may have added local symbols to the
    // static symbol table.
    finalizeSynthetic(ctx, ctx.in.symTab.get());
    finalizeSynthetic(ctx, ctx.in.debugNames.get());
    finalizeSynthetic(ctx, ctx.in.ppc64LongBranchTarget.get());
    finalizeSynthetic(ctx, ctx.in.armCmseSGSection.get());
  }

  // Relaxation to delete inter-basic block jumps created by basic block
  // sections. Run after ctx.in.symTab is finalized as optimizeBasicBlockJumps
  // can relax jump instructions based on symbol offset.
  if (ctx.arg.optimizeBBJumps)
    optimizeBasicBlockJumps();

  // Fill other section headers. The dynamic table is finalized
  // at the end because some tags like RELSZ depend on result
  // of finalizing other sections.
  for (OutputSection *sec : ctx.outputSections)
    sec->finalize(ctx);

  ctx.script->checkFinalScriptConditions();

  if (ctx.arg.emachine == EM_ARM && !ctx.arg.isLE && ctx.arg.armBe8) {
    addArmInputSectionMappingSymbols(ctx);
    sortArmMappingSymbols(ctx);
  }
}

// Ensure data sections are not mixed with executable sections when
// --execute-only is used. --execute-only make pages executable but not
// readable.
void Writer::checkExecuteOnly() {
  if (!ctx.arg.executeOnly)
    return;

  SmallVector<InputSection *, 0> storage;
  for (OutputSection *osec : ctx.outputSections)
    if (osec->flags & SHF_EXECINSTR)
      for (InputSection *isec : getInputSections(*osec, storage))
        if (!(isec->flags & SHF_EXECINSTR))
          ErrAlways(ctx) << "cannot place " << isec << " into " << osec->name
                         << ": --execute-only does not support intermingling "
                            "data and code";
}

// Check which input sections of RX output sections don't have the
// SHF_AARCH64_PURECODE or SHF_ARM_PURECODE flag set.
void Writer::checkExecuteOnlyReport() {
  if (ctx.arg.zExecuteOnlyReport == ReportPolicy::None)
    return;

  auto reportUnless = [&](bool cond) -> ELFSyncStream {
    if (cond)
      return {ctx, DiagLevel::None};
    return {ctx, toDiagLevel(ctx.arg.zExecuteOnlyReport)};
  };

  uint64_t purecodeFlag =
      ctx.arg.emachine == EM_AARCH64 ? SHF_AARCH64_PURECODE : SHF_ARM_PURECODE;
  StringRef purecodeFlagName = ctx.arg.emachine == EM_AARCH64
                                   ? "SHF_AARCH64_PURECODE"
                                   : "SHF_ARM_PURECODE";
  SmallVector<InputSection *, 0> storage;
  for (OutputSection *osec : ctx.outputSections) {
    if (osec->getPhdrFlags() != (PF_R | PF_X))
      continue;
    for (InputSection *sec : getInputSections(*osec, storage)) {
      if (isa<SyntheticSection>(sec))
        continue;
      reportUnless(sec->flags & purecodeFlag)
          << "-z execute-only-report: " << sec << " does not have "
          << purecodeFlagName << " flag set";
    }
  }
}

// The linker is expected to define SECNAME_start and SECNAME_end
// symbols for a few sections. This function defines them.
void Writer::addStartEndSymbols() {
  // If the associated output section does not exist, there is ambiguity as to
  // how we define _start and _end symbols for an init/fini section. Users
  // expect no "undefined symbol" linker errors and loaders expect equal
  // st_value but do not particularly care whether the symbols are defined or
  // not. We retain the output section so that the section indexes will be
  // correct.
  auto define = [=](StringRef start, StringRef end, OutputSection *os) {
    if (os) {
      Defined *startSym = addOptionalRegular(ctx, start, os, 0);
      Defined *stopSym = addOptionalRegular(ctx, end, os, -1);
      if (startSym || stopSym)
        os->usedInExpression = true;
    } else {
      addOptionalRegular(ctx, start, ctx.out.elfHeader.get(), 0);
      addOptionalRegular(ctx, end, ctx.out.elfHeader.get(), 0);
    }
  };

  define("__preinit_array_start", "__preinit_array_end", ctx.out.preinitArray);
  define("__init_array_start", "__init_array_end", ctx.out.initArray);
  define("__fini_array_start", "__fini_array_end", ctx.out.finiArray);

  // As a special case, don't unnecessarily retain .ARM.exidx, which would
  // create an empty PT_ARM_EXIDX.
  if (OutputSection *sec = findSection(ctx, ".ARM.exidx"))
    define("__exidx_start", "__exidx_end", sec);
}

// If a section name is valid as a C identifier (which is rare because of
// the leading '.'), linkers are expected to define __start_<secname> and
// __stop_<secname> symbols. They are at beginning and end of the section,
// respectively. This is not requested by the ELF standard, but GNU ld and
// gold provide the feature, and used by many programs.
void Writer::addStartStopSymbols(OutputSection &osec) {
  StringRef s = osec.name;
  if (!isValidCIdentifier(s))
    return;
  StringSaver &ss = ctx.saver;
  Defined *startSym = addOptionalRegular(ctx, ss.save("__start_" + s), &osec, 0,
                                         ctx.arg.zStartStopVisibility);
  Defined *stopSym = addOptionalRegular(ctx, ss.save("__stop_" + s), &osec, -1,
                                        ctx.arg.zStartStopVisibility);
  if (startSym || stopSym)
    osec.usedInExpression = true;
}

static bool needsPtLoad(OutputSection *sec) {
  if (!(sec->flags & SHF_ALLOC))
    return false;

  // Don't allocate VA space for TLS NOBITS sections. The PT_TLS PHDR is
  // responsible for allocating space for them, not the PT_LOAD that
  // contains the TLS initialization image.
  if ((sec->flags & SHF_TLS) && sec->type == SHT_NOBITS)
    return false;
  return true;
}

// Adjust phdr flags according to certain options.
static uint64_t computeFlags(Ctx &ctx, uint64_t flags) {
  if (ctx.arg.omagic)
    return PF_R | PF_W | PF_X;
  if (ctx.arg.executeOnly && (flags & PF_X))
    return flags & ~PF_R;
  return flags;
}

// Decide which program headers to create and which sections to include in each
// one.
SmallVector<std::unique_ptr<PhdrEntry>, 0> Writer::createPhdrs() {
  SmallVector<std::unique_ptr<PhdrEntry>, 0> ret;
  auto addHdr = [&, &ctx = ctx](unsigned type, unsigned flags) -> PhdrEntry * {
    ret.push_back(std::make_unique<PhdrEntry>(ctx, type, flags));
    return ret.back().get();
  };

  // Add the first PT_LOAD segment for regular output sections.
  uint64_t flags = computeFlags(ctx, PF_R);
  PhdrEntry *load = nullptr;

  // nmagic or omagic output does not have PT_PHDR, PT_INTERP, or the readonly
  // PT_LOAD.
  if (!ctx.arg.nmagic && !ctx.arg.omagic) {
    // The first phdr entry is PT_PHDR which describes the program header
    // itself.
    addHdr(PT_PHDR, PF_R)->add(ctx.out.programHeaders.get());

    // PT_INTERP must be the second entry if exists.
    if (OutputSection *cmd = findSection(ctx, ".interp"))
      addHdr(PT_INTERP, cmd->getPhdrFlags())->add(cmd);

    // Add the headers. We will remove them if they don't fit.
    load = addHdr(PT_LOAD, flags);
    load->add(ctx.out.elfHeader.get());
    load->add(ctx.out.programHeaders.get());
  }

  // PT_GNU_RELRO includes all sections that should be marked as read-only by
  // dynamic linker after processing relocations. Create one PT_GNU_RELRO for
  // each run of contiguous relro sections. No diagnostics even if some loaders
  // only honor one PT_GNU_RELRO.
  SmallVector<std::unique_ptr<PhdrEntry>, 0> relRos;
  SmallPtrSet<OutputSection *, 1> relroEnds;
  PhdrEntry *activeRelRo = nullptr;
  for (OutputSection *sec : ctx.outputSections) {
    if (!needsPtLoad(sec))
      continue;
    if (isRelroSection(ctx, sec)) {
      if (!activeRelRo) {
        relRos.push_back(std::make_unique<PhdrEntry>(ctx, PT_GNU_RELRO, PF_R));
        activeRelRo = relRos.back().get();
      }
      activeRelRo->add(sec);
    } else if (activeRelRo) {
      activeRelRo = nullptr;
      relroEnds.insert(sec);
    }
  }

  for (OutputSection *sec : ctx.outputSections) {
    if (!needsPtLoad(sec))
      continue;

    // Segments are contiguous memory regions that has the same attributes
    // (e.g. executable or writable). There is one phdr for each segment.
    // Therefore, we need to create a new phdr when the next section has
    // incompatible flags or is loaded at a discontiguous address or memory
    // region using AT or AT> linker script command, respectively.
    //
    // As an exception, we don't create a separate load segment for the ELF
    // headers, even if the first "real" output has an AT or AT> attribute.
    //
    // In addition, NOBITS sections should only be placed at the end of a LOAD
    // segment (since it's represented as p_filesz < p_memsz). If we have a
    // not-NOBITS section after a NOBITS, we create a new LOAD for the latter
    // even if flags match, so as not to require actually writing the
    // supposed-to-be-NOBITS section to the output file. (However, we cannot do
    // so when hasSectionsCommand, since we cannot introduce the extra alignment
    // needed to create a new LOAD)
    uint64_t newFlags = computeFlags(ctx, sec->getPhdrFlags());
    uint64_t incompatible = flags ^ newFlags;
    if (!(newFlags & PF_W)) {
      // When --no-rosegment is specified, RO and RX sections are compatible.
      if (ctx.arg.singleRoRx)
        incompatible &= ~PF_X;
      // When --no-xosegment is specified (the default), XO and RX sections are
      // compatible.
      if (ctx.arg.singleXoRx)
        incompatible &= ~PF_R;
    }
    if (incompatible)
      load = nullptr;

    bool sameLMARegion =
        load && !sec->lmaExpr && sec->lmaRegion == load->firstSec->lmaRegion;
    if (load && !relroEnds.contains(sec) &&
        sec->memRegion == load->firstSec->memRegion &&
        (sameLMARegion || load->lastSec == ctx.out.programHeaders.get()) &&
        (ctx.script->hasSectionsCommand || sec->type == SHT_NOBITS ||
         load->lastSec->type != SHT_NOBITS)) {
      load->p_flags |= newFlags;
    } else {
      load = addHdr(PT_LOAD, newFlags);
      flags = newFlags;
    }

    load->add(sec);
  }

  // Add a TLS segment if any.
  auto tlsHdr = std::make_unique<PhdrEntry>(ctx, PT_TLS, PF_R);
  for (OutputSection *sec : ctx.outputSections)
    if (sec->flags & SHF_TLS)
      tlsHdr->add(sec);
  if (tlsHdr->firstSec)
    ret.push_back(std::move(tlsHdr));

  // Add an entry for .dynamic.
  if (ctx.in.dynamic)
    if (OutputSection *sec = ctx.in.dynamic->getParent())
      addHdr(PT_DYNAMIC, sec->getPhdrFlags())->add(sec);

  for (std::unique_ptr<PhdrEntry> &phdr : relRos) {
    phdr->p_align = 1;
    ret.push_back(std::move(phdr));
  }

  // PT_GNU_EH_FRAME is a special section pointing on .eh_frame_hdr.
  if (ctx.in.ehFrameHdr && ctx.in.ehFrameHdr->isNeeded())
    addHdr(PT_GNU_EH_FRAME, ctx.in.ehFrameHdr->getParent()->getPhdrFlags())
        ->add(ctx.in.ehFrameHdr->getParent());

  if (ctx.arg.osabi == ELFOSABI_OPENBSD) {
    // PT_OPENBSD_MUTABLE makes the dynamic linker fill the segment with
    // zero data, like bss, but it can be treated differently.
    if (OutputSection *cmd = findSection(ctx, ".openbsd.mutable"))
      addHdr(PT_OPENBSD_MUTABLE, cmd->getPhdrFlags())->add(cmd);

    // PT_OPENBSD_RANDOMIZE makes the dynamic linker fill the segment
    // with random data.
    if (OutputSection *cmd = findSection(ctx, ".openbsd.randomdata"))
      addHdr(PT_OPENBSD_RANDOMIZE, cmd->getPhdrFlags())->add(cmd);

    // PT_OPENBSD_SYSCALLS makes the kernel and dynamic linker register
    // system call sites.
    if (OutputSection *cmd = findSection(ctx, ".openbsd.syscalls"))
      addHdr(PT_OPENBSD_SYSCALLS, cmd->getPhdrFlags())->add(cmd);
  }

  if (ctx.arg.zGnustack != GnuStackKind::None) {
    // PT_GNU_STACK is a special section to tell the loader to make the
    // pages for the stack non-executable. If you really want an executable
    // stack, you can pass -z execstack, but that's not recommended for
    // security reasons.
    unsigned perm = PF_R | PF_W;
    if (ctx.arg.zGnustack == GnuStackKind::Exec)
      perm |= PF_X;
    addHdr(PT_GNU_STACK, perm)->p_memsz = ctx.arg.zStackSize;
  }

  // PT_OPENBSD_NOBTCFI is an OpenBSD-specific header to mark that the
  // executable is expected to violate branch-target CFI checks.
  if (ctx.arg.zNoBtCfi)
    addHdr(PT_OPENBSD_NOBTCFI, PF_X);

  // PT_OPENBSD_WXNEEDED is a OpenBSD-specific header to mark the executable
  // is expected to perform W^X violations, such as calling mprotect(2) or
  // mmap(2) with PROT_WRITE | PROT_EXEC, which is prohibited by default on
  // OpenBSD.
  if (ctx.arg.zWxneeded)
    addHdr(PT_OPENBSD_WXNEEDED, PF_X);

  if (OutputSection *cmd = findSection(ctx, ".note.gnu.property"))
    addHdr(PT_GNU_PROPERTY, PF_R)->add(cmd);

  // Create one PT_NOTE per a group of contiguous SHT_NOTE sections with the
  // same alignment.
  PhdrEntry *note = nullptr;
  for (OutputSection *sec : ctx.outputSections) {
    if (sec->type == SHT_NOTE && (sec->flags & SHF_ALLOC)) {
      if (!note || sec->lmaExpr || note->lastSec->addralign != sec->addralign)
        note = addHdr(PT_NOTE, PF_R);
      note->add(sec);
    } else {
      note = nullptr;
    }
  }
  return ret;
}

void Writer::addPhdrForSection(unsigned shType, unsigned pType,
                               unsigned pFlags) {
  auto i = llvm::find_if(ctx.outputSections, [=](OutputSection *cmd) {
    return cmd->type == shType;
  });
  if (i == ctx.outputSections.end())
    return;

  auto entry = std::make_unique<PhdrEntry>(ctx, pType, pFlags);
  entry->add(*i);
  ctx.phdrs.push_back(std::move(entry));
}

// Place the first section of each PT_LOAD to a different page (of maxPageSize).
// This is achieved by assigning an alignment expression to addrExpr of each
// such section.
void Writer::fixSectionAlignments() {
  const PhdrEntry *prev;
  auto pageAlign = [&, &ctx = this->ctx](const PhdrEntry *p) {
    OutputSection *cmd = p->firstSec;
    if (!cmd)
      return;
    cmd->alignExpr = [align = cmd->addralign]() { return align; };
    if (!cmd->addrExpr) {
      // Prefer advancing to align(dot, maxPageSize) + dot%maxPageSize to avoid
      // padding in the file contents.
      //
      // When -z separate-code is used we must not have any overlap in pages
      // between an executable segment and a non-executable segment. We align to
      // the next maximum page size boundary on transitions between executable
      // and non-executable segments.
      if (ctx.arg.zSeparate == SeparateSegmentKind::Loadable ||
          (ctx.arg.zSeparate == SeparateSegmentKind::Code && prev &&
           (prev->p_flags & PF_X) != (p->p_flags & PF_X)))
        cmd->addrExpr = [&ctx = this->ctx] {
          return alignToPowerOf2(ctx.script->getDot(), ctx.arg.maxPageSize);
        };
      // PT_TLS is at the start of the first RW PT_LOAD. If `p` includes PT_TLS,
      // it must be the RW. Align to p_align(PT_TLS) to make sure
      // p_vaddr(PT_LOAD)%p_align(PT_LOAD) = 0. Otherwise, if
      // sh_addralign(.tdata) < sh_addralign(.tbss), we will set p_align(PT_TLS)
      // to sh_addralign(.tbss), while p_vaddr(PT_TLS)=p_vaddr(PT_LOAD) may not
      // be congruent to 0 modulo p_align(PT_TLS).
      //
      // Technically this is not required, but as of 2019, some dynamic loaders
      // don't handle p_vaddr%p_align != 0 correctly, e.g. glibc (i386 and
      // x86-64) doesn't make runtime address congruent to p_vaddr modulo
      // p_align for dynamic TLS blocks (PR/24606), FreeBSD rtld has the same
      // bug, musl (TLS Variant 1 architectures) before 1.1.23 handled TLS
      // blocks correctly. We need to keep the workaround for a while.
      else if (ctx.tlsPhdr && ctx.tlsPhdr->firstSec == p->firstSec)
        cmd->addrExpr = [&ctx] {
          return alignToPowerOf2(ctx.script->getDot(), ctx.arg.maxPageSize) +
                 alignToPowerOf2(ctx.script->getDot() % ctx.arg.maxPageSize,
                                 ctx.tlsPhdr->p_align);
        };
      else
        cmd->addrExpr = [&ctx] {
          return alignToPowerOf2(ctx.script->getDot(), ctx.arg.maxPageSize) +
                 ctx.script->getDot() % ctx.arg.maxPageSize;
        };
    }
  };

  prev = nullptr;
  for (auto &ph : ctx.phdrs)
    if (ph->p_type == PT_LOAD && ph->firstSec) {
      pageAlign(ph.get());
      prev = ph.get();
    }
}

// Compute an in-file position for a given section. The file offset must be the
// same with its virtual address modulo the page size, so that the loader can
// load executables without any address adjustment.
static uint64_t computeFileOffset(Ctx &ctx, OutputSection *os, uint64_t off,
                                  PhdrEntry *nobitsLoad) {
  // The first section in a PT_LOAD has to have congruent offset and address
  // modulo the maximum page size.
  if (os->ptLoad && os->ptLoad->firstSec == os)
    return alignTo(off, os->ptLoad->p_align, os->addr);

  // File offsets are not significant for .bss sections other than the first one
  // in a PT_LOAD/PT_TLS. By convention, we keep section offsets monotonically
  // increasing rather than setting to zero.
  if (os->type == SHT_NOBITS && (!ctx.tlsPhdr || ctx.tlsPhdr->firstSec != os))
    return off;

  // If the section is not in a PT_LOAD, we just have to align it.
  if (!os->ptLoad)
     return alignToPowerOf2(off, os->addralign);

  // An empty section after a NOBITS section in the same PT_LOAD has no file
  // contents either. Skip the formula below, which would reserve file bytes
  // for the NOBITS section and inflate p_filesz.
  if (os->size == 0 && os->ptLoad == nobitsLoad)
    return off;

  // If two sections share the same PT_LOAD the file offset is calculated
  // using this formula: Off2 = Off1 + (VA2 - VA1).
  OutputSection *first = os->ptLoad->firstSec;
  return first->offset + os->addr - first->addr;
}

void Writer::assignFileOffsetsBinary() {
  // Compute the minimum LMA of all non-empty non-NOBITS sections as minAddr.
  auto needsOffset = [](OutputSection &sec) {
    return sec.type != SHT_NOBITS && (sec.flags & SHF_ALLOC) && sec.size > 0;
  };
  uint64_t minAddr = UINT64_MAX;
  for (OutputSection *sec : ctx.outputSections)
    if (needsOffset(*sec)) {
      sec->offset = sec->getLMA();
      minAddr = std::min(minAddr, sec->offset);
    }

  // Sections are laid out at LMA minus minAddr.
  fileSize = 0;
  for (OutputSection *sec : ctx.outputSections)
    if (needsOffset(*sec)) {
      sec->offset -= minAddr;
      fileSize = std::max(fileSize, sec->offset + sec->size);
    }
}

static std::string rangeToString(uint64_t addr, uint64_t len) {
  return "[0x" + utohexstr(addr) + ", 0x" + utohexstr(addr + len - 1) + "]";
}

// Assign file offsets to output sections.
void Writer::assignFileOffsets() {
  ctx.out.programHeaders->offset = ctx.out.elfHeader->size;
  uint64_t off = ctx.out.elfHeader->size + ctx.out.programHeaders->size;

  PhdrEntry *lastRX = nullptr;
  for (auto &p : ctx.phdrs)
    if (p->p_type == PT_LOAD && (p->p_flags & PF_X))
      lastRX = p.get();

  // Layout SHF_ALLOC sections before non-SHF_ALLOC sections. A non-SHF_ALLOC
  // will not occupy file offsets contained by a PT_LOAD.
  PhdrEntry *nobitsLoad = nullptr;
  for (OutputSection *sec : ctx.outputSections) {
    if (!(sec->flags & SHF_ALLOC))
      continue;
    off = computeFileOffset(ctx, sec, off, nobitsLoad);
    sec->offset = off;
    if (sec->type != SHT_NOBITS)
      off += sec->size;
    else if (sec->ptLoad)
      nobitsLoad = sec->ptLoad;

    // If this is a last section of the last executable segment and that
    // segment is the last loadable segment, align the offset of the
    // following section to avoid loading non-segments parts of the file.
    if (ctx.arg.zSeparate != SeparateSegmentKind::None && lastRX &&
        lastRX->lastSec == sec)
      off = alignToPowerOf2(off, ctx.arg.maxPageSize);
  }
  for (OutputSection *osec : ctx.outputSections) {
    if (osec->flags & SHF_ALLOC)
      continue;
    osec->offset = alignToPowerOf2(off, osec->addralign);
    off = osec->offset + osec->size;
  }

  sectionHeaderOff = alignToPowerOf2(off, ctx.arg.wordsize);
  fileSize = sectionHeaderOff +
             (ctx.outputSections.size() + 1) *
                 (ctx.arg.is64 ? sizeof(ELF64LE::Shdr) : sizeof(ELF32LE::Shdr));

  // Our logic assumes that sections have rising VA within the same segment.
  // With use of linker scripts it is possible to violate this rule and get file
  // offset overlaps or overflows. That should never happen with a valid script
  // which does not move the location counter backwards and usually scripts do
  // not do that. Unfortunately, there are apps in the wild, for example, Linux
  // kernel, which control segment distribution explicitly and move the counter
  // backwards, so we have to allow doing that to support linking them. We
  // perform non-critical checks for overlaps in checkSectionOverlap(), but here
  // we want to prevent file size overflows because it would crash the linker.
  for (OutputSection *sec : ctx.outputSections) {
    if (sec->type == SHT_NOBITS)
      continue;
    if ((sec->offset > fileSize) || (sec->offset + sec->size > fileSize))
      ErrAlways(ctx) << "unable to place section " << sec->name
                     << " at file offset "
                     << rangeToString(sec->offset, sec->size)
                     << "; check your linker script for overflows";
  }
}

// Finalize the program headers. We call this function after we assign
// file offsets and VAs to all sections.
void Writer::setPhdrs() {
  for (std::unique_ptr<PhdrEntry> &p : ctx.phdrs) {
    OutputSection *first = p->firstSec;
    OutputSection *last = p->lastSec;

    // .ARM.exidx sections may not be within a single .ARM.exidx
    // output section. We always want to describe just the
    // SyntheticSection.
    if (ctx.in.armExidx && p->p_type == PT_ARM_EXIDX) {
      p->p_filesz = ctx.in.armExidx->getSize();
      p->p_memsz = p->p_filesz;
      p->p_offset = first->offset + ctx.in.armExidx->outSecOff;
      p->p_vaddr = first->addr + ctx.in.armExidx->outSecOff;
      p->p_align = ctx.in.armExidx->addralign();
      if (!p->hasLMA)
        p->p_paddr = first->getLMA() + ctx.in.armExidx->outSecOff;
      return;
    }

    if (first) {
      p->p_filesz = last->offset - first->offset;
      if (last->type != SHT_NOBITS)
        p->p_filesz += last->size;

      p->p_memsz = last->addr + last->size - first->addr;
      p->p_offset = first->offset;
      p->p_vaddr = first->addr;

      if (!p->hasLMA)
        p->p_paddr = first->getLMA();
    }
  }
}

// A helper struct for checkSectionOverlap.
namespace {
struct SectionOffset {
  OutputSection *sec;
  uint64_t offset;
};
} // namespace

// Check whether sections overlap for a specific address range (file offsets,
// load and virtual addresses).
static void checkOverlap(Ctx &ctx, StringRef name,
                         std::vector<SectionOffset> &sections,
                         bool isVirtualAddr) {
  llvm::sort(sections, [=](const SectionOffset &a, const SectionOffset &b) {
    return a.offset < b.offset;
  });

  // Finding overlap is easy given a vector is sorted by start position.
  // If an element starts before the end of the previous element, they overlap.
  for (size_t i = 1, end = sections.size(); i < end; ++i) {
    SectionOffset a = sections[i - 1];
    SectionOffset b = sections[i];
    if (b.offset >= a.offset + a.sec->size)
      continue;

    // If both sections are in OVERLAY we allow the overlapping of virtual
    // addresses, because it is what OVERLAY was designed for.
    if (isVirtualAddr && a.sec->inOverlay && b.sec->inOverlay)
      continue;

    Err(ctx) << "section " << a.sec->name << " " << name
             << " range overlaps with " << b.sec->name << "\n>>> "
             << a.sec->name << " range is "
             << rangeToString(a.offset, a.sec->size) << "\n>>> " << b.sec->name
             << " range is " << rangeToString(b.offset, b.sec->size);
  }
}

// MZ segment offsets are VMAs relative to a segment origin. With AT(), the
// origin is the difference between the section's physical load address and
// its linked near offset.
static std::optional<uint64_t> getMZSegmentOrigin(const OutputSection &sec) {
  uint64_t lma = sec.getLMA();
  if (lma < sec.addr)
    return std::nullopt;
  return lma - sec.addr;
}

// Near PC-relative references can only reach symbols that share the caller's
// MZ segment origin. Different output sections may both have VMA zero while
// AT() gives them distinct load origins, so the usual PC-relative overflow
// check cannot detect an invalid cross-segment call.
static bool checkMZPC16SegmentOrigins(Ctx &ctx) {
  if (!ctx.arg.isIA16)
    return false;

  for (OutputSection *sourceSec : ctx.outputSections) {
    if (!(sourceSec->flags & SHF_EXECINSTR))
      continue;
    std::optional<uint64_t> sourceOrigin = getMZSegmentOrigin(*sourceSec);
    if (!sourceOrigin)
      continue;

    for (SectionCommand *cmd : sourceSec->commands) {
      auto *isd = dyn_cast<InputSectionDescription>(cmd);
      if (!isd)
        continue;
      for (InputSection *isec : isd->sections) {
        for (const Relocation &rel : isec->relocs()) {
          if (rel.type != R_386_PC16 || !rel.sym || !rel.sym->isDefined())
            continue;
          OutputSection *targetSec = rel.sym->getOutputSection();
          if (!targetSec || !(targetSec->flags & SHF_EXECINSTR))
            continue;
          std::optional<uint64_t> targetOrigin =
              getMZSegmentOrigin(*targetSec);
          if (!targetOrigin || *sourceOrigin == *targetOrigin)
            continue;

          ErrAlways(ctx)
              << "MZ R_386_PC16 relocation from section " << sourceSec->name
              << " to symbol " << rel.sym->getName() << " in section "
              << targetSec->name << " crosses executable segment origins"
              << " (source origin 0x" << utohexstr(*sourceOrigin)
              << ", target origin 0x" << utohexstr(*targetOrigin)
              << "); use a far reference or keep both symbols in one segment";
          return true;
        }
      }
    }
  }
  return false;
}

// Check for overlapping sections and address overflows.
//
// In this function we check that none of the output sections have overlapping
// file offsets. For SHF_ALLOC sections we also check that the load address
// ranges and the virtual address ranges don't overlap
void Writer::checkSections() {
  // First, check that section's VAs fit in available address space for target.
  for (OutputSection *os : ctx.outputSections)
    if ((os->addr + os->size < os->addr) ||
        (!ctx.arg.is64 && os->addr + os->size > uint64_t(UINT32_MAX) + 1))
      Err(ctx) << "section " << os->name << " at 0x"
               << utohexstr(os->addr, true) << " of size 0x"
               << utohexstr(os->size, true)
               << " exceeds available address space";
    else if (ctx.arg.oFormatMZ && os->getLMA() + os->size < os->getLMA())
      Err(ctx) << "MZ section " << os->name
               << " exceeds the load address space";

  // Check for overlapping file offsets. In this case we need to skip any
  // section marked as SHT_NOBITS. These sections don't actually occupy space in
  // the file so Sec->Offset + Sec->Size can overlap with others. If --oformat
  // binary is specified only add SHF_ALLOC sections are added to the output
  // file so we skip any non-allocated sections in that case. OMF serializes
  // sections as records, not at OutputSection::offset (which stays zero).
  // Its record writer validates segment and fixup sizes separately.
  std::vector<SectionOffset> fileOffs;
  for (OutputSection *sec : ctx.outputSections)
    if (!ctx.arg.oFormatOMF && sec->size > 0 && sec->type != SHT_NOBITS &&
        ((!ctx.arg.oFormatBinary && !ctx.arg.oFormatMZ && !ctx.arg.oFormatELKS && !ctx.arg.oFormatOMF && !ctx.arg.oFormatROM && !ctx.arg.oFormatNE && !ctx.arg.oFormatLE) || (sec->flags & SHF_ALLOC)))
      fileOffs.push_back({sec, sec->offset});
  checkOverlap(ctx, "file", fileOffs, false);

  // When linking with -r there is no need to check for overlapping virtual/load
  // addresses since those addresses will only be assigned when the final
  // executable/shared object is created.
  if (ctx.arg.relocatable)
    return;

  // Checking for overlapping virtual and load addresses only needs to take
  // into account SHF_ALLOC sections since others will not be loaded.
  // Furthermore, we also need to skip SHF_TLS sections since these will be
  // mapped to other addresses at runtime and can therefore have overlapping
  // ranges in the file.
  std::vector<SectionOffset> vmas;
  for (OutputSection *sec : ctx.outputSections)
    if (sec->size > 0 && (sec->flags & SHF_ALLOC) && !(sec->flags & SHF_TLS))
      vmas.push_back({sec, sec->addr});
  // IA16 binary scripts can assign independent CS/DS offset spaces using
  // explicit MEMORY regions. Check each such space independently, but only
  // when every section has an explicit region. File and load address checks
  // remain global. Partition before checking so an interleaved section from
  // another region cannot conceal overlap within one region.
  if (ctx.arg.isIA16 && ctx.arg.oFormatMZ) {
    DenseMap<uint64_t, std::vector<SectionOffset>> vmaGroups;
    for (const SectionOffset &s : vmas) {
      std::optional<uint64_t> origin = getMZSegmentOrigin(*s.sec);
      if (!origin) {
        Err(ctx) << "MZ section " << s.sec->name
                 << " has a load address below its virtual address";
        continue;
      }
      if (*origin % 16 != 0) {
        Err(ctx) << "MZ segment origin for section " << s.sec->name
                 << " is not paragraph aligned";
        continue;
      }
      vmaGroups[*origin].push_back(s);
    }
    for (auto &group : vmaGroups)
      checkOverlap(ctx, "virtual address", group.second, true);
  } else if (ctx.arg.isIA16 && ctx.arg.oFormatBinary &&
             llvm::all_of(vmas, [](const SectionOffset &s) {
               return s.sec->memRegion != nullptr &&
                      !s.sec->memoryRegionName.empty();
             })) {
    SmallVector<MemoryRegion *, 0> regions;
    for (const SectionOffset &s : vmas)
      if (!llvm::is_contained(regions, s.sec->memRegion))
        regions.push_back(s.sec->memRegion);
    for (MemoryRegion *region : regions) {
      std::vector<SectionOffset> regionVMAs;
      for (const SectionOffset &s : vmas)
        if (s.sec->memRegion == region)
          regionVMAs.push_back(s);
      checkOverlap(ctx, "virtual address", regionVMAs, true);
    }
  } else {
    checkOverlap(ctx, "virtual address", vmas, true);
  }

  // Finally, check that the load addresses don't overlap. This will
  // usually be the same as the virtual addresses but can be different
  // when using a linker script with AT(). SHT_NOBITS sections consume
  // no space in the file so their load address is normally unimportant,
  // except for MZ where NOBITS still occupies resident DOS memory.
  // Following GNU ld we permit the load address of a SHT_PROGBITS section
  // to overlap the load address of a SHT_NOBITS section. This is used
  // by embedded systems that copy the SHT_PROGBITS sections to a
  // non-overlapping VMA before the SHT_NOBITS section is zero-initialized.
  std::vector<SectionOffset> lmas;
  for (OutputSection *sec : ctx.outputSections)
    if (sec->size > 0 && (ctx.arg.oFormatMZ || sec->type != SHT_NOBITS) &&
        (sec->flags & SHF_ALLOC) && !(sec->flags & SHF_TLS))
      lmas.push_back({sec, sec->getLMA()});
  checkOverlap(ctx, "load address", lmas, false);
}

// The entry point address is chosen in the following ways.
//
// 1. the '-e' entry command-line option;
// 2. the ENTRY(symbol) command in a linker control script;
// 3. the value of the symbol _start, if present;
// 4. the number represented by the entry symbol, if it is a number;
// 5. the address 0.
static uint64_t getEntryAddr(Ctx &ctx) {
  // Case 1, 2 or 3
  if (Symbol *b = ctx.symtab->find(ctx.arg.entry))
    return b->getVA(ctx);

  // Case 4
  uint64_t addr;
  if (to_integer(ctx.arg.entry, addr))
    return addr;

  // Case 5
  if (ctx.arg.warnMissingEntry)
    Warn(ctx) << "cannot find entry symbol " << ctx.arg.entry
              << "; not setting start address";
  return 0;
}

static uint16_t getELFType(Ctx &ctx) {
  if (ctx.arg.isPic)
    return ET_DYN;
  if (ctx.arg.relocatable)
    return ET_REL;
  return ET_EXEC;
}

template <class ELFT> void Writer::writeHeader() {
  using Elf_Ehdr = typename ELFT::Ehdr;
  using Elf_Shdr = typename ELFT::Shdr;
  writeEhdr<ELFT>(ctx, ctx.bufferStart);
  writePhdrs<ELFT>(ctx, ctx.bufferStart + sizeof(Elf_Ehdr));

  auto *eHdr = reinterpret_cast<Elf_Ehdr *>(ctx.bufferStart);
  eHdr->e_type = getELFType(ctx);
  eHdr->e_entry = getEntryAddr(ctx);

  // If -z nosectionheader is specified, omit the section header table.
  if (!ctx.in.shStrTab)
    return;
  eHdr->e_shoff = sectionHeaderOff;

  // Write the section header table.
  //
  // The ELF header can only store numbers up to SHN_LORESERVE in the e_shnum
  // and e_shstrndx fields. When the value of one of these fields exceeds
  // SHN_LORESERVE ELF requires us to put sentinel values in the ELF header and
  // use fields in the section header at index 0 to store
  // the value. The sentinel values and fields are:
  // e_shnum = 0, SHdrs[0].sh_size = number of sections.
  // e_shstrndx = SHN_XINDEX, SHdrs[0].sh_link = .shstrtab section index.
  auto *sHdrs = reinterpret_cast<Elf_Shdr *>(ctx.bufferStart + eHdr->e_shoff);
  size_t num = ctx.outputSections.size() + 1;
  if (num >= SHN_LORESERVE)
    sHdrs->sh_size = num;
  else
    eHdr->e_shnum = num;

  uint32_t strTabIndex = ctx.in.shStrTab->getParent()->sectionIndex;
  if (strTabIndex >= SHN_LORESERVE) {
    sHdrs->sh_link = strTabIndex;
    eHdr->e_shstrndx = SHN_XINDEX;
  } else {
    eHdr->e_shstrndx = strTabIndex;
  }

  for (OutputSection *sec : ctx.outputSections)
    sec->writeHeaderTo<ELFT>(++sHdrs);
}

// Open a result file.
void Writer::openFile() {
  uint64_t maxSize = ctx.arg.is64 ? INT64_MAX : UINT32_MAX;
  if (fileSize != size_t(fileSize) || maxSize < fileSize) {
    std::string msg;
    raw_string_ostream s(msg);
    s << "output file too large: " << fileSize << " bytes\n"
      << "section sizes:\n";
    for (OutputSection *os : ctx.outputSections)
      s << os->name << ' ' << os->size << "\n";
    ErrAlways(ctx) << msg;
    return;
  }

  unlinkAsync(ctx.arg.outputFile);
  unsigned flags = 0;
  if (!ctx.arg.relocatable)
    flags |= FileOutputBuffer::F_executable;
  if (!ctx.arg.mmapOutputFile)
    flags |= FileOutputBuffer::F_in_memory;
  Expected<std::unique_ptr<FileOutputBuffer>> bufferOrErr =
      FileOutputBuffer::create(ctx.arg.outputFile, fileSize, flags);

  if (!bufferOrErr) {
    ErrAlways(ctx) << "failed to open " << ctx.arg.outputFile << ": "
                   << bufferOrErr.takeError();
    return;
  }
  buffer = std::move(*bufferOrErr);
  ctx.bufferStart = buffer->getBufferStart();
}

template <class ELFT> void Writer::writeSectionsBinary() {
  parallel::TaskGroup tg;
  for (OutputSection *sec : ctx.outputSections)
    if (sec->flags & SHF_ALLOC)
      sec->writeTo<ELFT>(ctx, ctx.bufferStart + sec->offset, tg);
}

// MZ EXE header structure (28 bytes).
static bool encodeMZAddress(Ctx &ctx, uint64_t linear, StringRef what,
                            uint16_t &segment, uint16_t &offset) {
  // A 16:16 real-mode address can represent at most FFFF:FFFF. Prefer a
  // canonical paragraph address while the paragraph fits; use FFFF:offset for
  // the small high-memory tail.
  constexpr uint64_t maxLinear = 0x10ffef;
  if (linear > maxLinear) {
    ErrAlways(ctx) << what << " at image offset 0x" << utohexstr(linear)
                   << " is outside the 16:16 MZ address range";
    return false;
  }
  if (linear <= 0xfffff) {
    segment = static_cast<uint16_t>(linear >> 4);
    offset = static_cast<uint16_t>(linear & 0xf);
  } else {
    segment = 0xffff;
    offset = static_cast<uint16_t>(linear - 0xffff0);
  }
  return true;
}

struct MZHeader {
  uint16_t signature;     // 0x5A4D ('MZ')
  uint16_t lastPageSize;  // bytes in last 512-byte page
  uint16_t numPages;      // total 512-byte pages
  uint16_t numRelocations;
  uint16_t headerSize;    // header size in 16-byte paragraphs
  uint16_t minAlloc;      // minimum extra paragraphs
  uint16_t maxAlloc;      // maximum extra paragraphs
  uint16_t initSS;        // initial SS relative to load segment
  uint16_t initSP;        // initial SP
  uint16_t checksum;
  uint16_t initIP;        // entry point offset
  uint16_t initCS;        // initial CS relative to load segment
  uint16_t relocTableOfs; // offset to relocation table
  uint16_t overlayNum;
};

// Only paragraph-valued GNU relocations need a DOS load-segment adjustment.
// The former private R_IA16_SEG16 value (2) is R_386_PC32 in GNU ELF.
static bool isMZSegmentRelocation(Ctx &ctx, const Relocation &rel) {
  if (rel.type != R_386_SEG16 && rel.type != R_386_SEGRELATIVE)
    return false;
  const Symbol *primary = rel.sym;
  if (primary && primary->isUndefined() &&
      primary->getName().ends_with("!"))
    primary = ctx.symtab->find(primary->getName().drop_back());
  // A null weak far pointer must remain null after DOS loads the image.
  // Preserve the fixup when a real definition overrides the weak reference.
  return !primary || !primary->isUndefWeak();
}

void Writer::assignFileOffsetsMZ() {
  auto needsOffset = [](OutputSection &sec) {
    return sec.type != SHT_NOBITS && (sec.flags & SHF_ALLOC) && sec.size > 0;
  };

  // Collect GNU segment relocations from all allocatable input sections.
  // These need MZ relocation table entries so the DOS loader can fix up
  // segment references at load time.
  //
  // We do a two-pass approach: first lay out with a preliminary header size
  // to determine section offsets, then collect relocation file offsets.

  // Count segment relocations to determine header size.
  unsigned numSegRelocs = 0;
  for (OutputSection *osec : ctx.outputSections) {
    if (!(osec->flags & SHF_ALLOC))
      continue;
    for (SectionCommand *cmd : osec->commands) {
      auto *isd = dyn_cast<InputSectionDescription>(cmd);
      if (!isd)
        continue;
      for (InputSection *isec : isd->sections)
        for (const Relocation &rel : isec->relocs())
          if (isMZSegmentRelocation(ctx, rel))
            ++numSegRelocs;
    }
  }

  // MZ header is 28 bytes. Relocation table starts at offset 28, each entry
  // is 4 bytes. Pad the total to a 16-byte paragraph boundary.
  if (numSegRelocs > UINT16_MAX) {
    ErrAlways(ctx) << "MZ relocation table has " << numSegRelocs
                   << " entries; the format limit is 65535";
    return;
  }
  uint64_t relocTableSize = uint64_t(numSegRelocs) * 4;
  mzHeaderSize = alignTo(28 + relocTableSize, 16);
  if (mzHeaderSize / 16 > UINT16_MAX) {
    ErrAlways(ctx) << "MZ header exceeds the 16-bit paragraph field";
    return;
  }

  bool hasInitializedSection = false;
  for (OutputSection *sec : ctx.outputSections)
    if (needsOffset(*sec))
      hasInitializedSection = true;

  if (!hasInitializedSection) {
    ErrAlways(ctx) << "MZ output has no initialized allocatable sections";
    return;
  }

  // Preserve physical load addresses in the image. Trimming the minimum LMA
  // would make absolute segment relocations disagree with where DOS loads the
  // corresponding data.
  fileSize = mzHeaderSize;
  for (OutputSection *sec : ctx.outputSections)
    if (needsOffset(*sec)) {
      uint64_t lma = sec->getLMA();
      if (lma > UINT64_MAX - mzHeaderSize ||
          lma + mzHeaderSize > UINT64_MAX - sec->size) {
        ErrAlways(ctx) << "MZ section " << sec->name
                       << " exceeds the load address space";
        return;
      }
      sec->offset = lma + mzHeaderSize;
      fileSize = std::max(fileSize, sec->offset + sec->size);
    }

  // Now collect the actual relocation entries with correct file offsets.
  // Each entry is (offset_in_file, segment_in_image) where segment_in_image
  // is the paragraph offset from the start of the load image.
  mzRelocations.clear();
  for (OutputSection *osec : ctx.outputSections) {
    if (!(osec->flags & SHF_ALLOC))
      continue;
    for (SectionCommand *cmd : osec->commands) {
      auto *isd = dyn_cast<InputSectionDescription>(cmd);
      if (!isd)
        continue;
      for (InputSection *isec : isd->sections) {
        for (const Relocation &rel : isec->relocs()) {
          if (!isMZSegmentRelocation(ctx, rel))
            continue;
          // File offset of this relocation within the MZ load image.
          uint64_t fileOff = osec->offset + isec->outSecOff + rel.offset;
          uint64_t imageOff = fileOff - mzHeaderSize;
          // MZ relocation entry: (offset, segment) within the load image.
          // The DOS loader reads the 16-bit word at segment:offset in the
          // loaded image and adds the actual load segment to it.
          // For a flat (single-segment) image, segment=0 and offset is the
          // byte offset from the start of the load image.
          // TODO: For multi-segment models, normalize into segment:offset
          // pairs where offset < 0x10 (paragraph-aligned segments).
          if (fileOff + 2 > fileSize) {
            ErrAlways(ctx) << "MZ relocation site lies outside the load image";
            return;
          }
          uint16_t relocSeg, relocOfs;
          if (!encodeMZAddress(ctx, imageOff, "MZ relocation", relocSeg,
                               relocOfs))
            return;
          mzRelocations.push_back({relocOfs, relocSeg});
        }
      }
    }
  }
}

static std::optional<uint64_t> getMZDataSegmentOrigin(Ctx &ctx) {
  if (Symbol *anchor = ctx.symtab->find("__dgroup!");
      anchor && anchor->isDefined()) {
    if (OutputSection *sec = anchor->getOutputSection())
      return getMZSegmentOrigin(*sec);
    return anchor->getVA(ctx);
  }

  for (StringRef name : {".data", ".rodata", ".bss", ".sdata", ".sbss",
                         ".ldata", ".lrodata", ".stack"})
    if (OutputSection *sec = findSection(ctx, name))
      if (std::optional<uint64_t> origin = getMZSegmentOrigin(*sec))
        return origin;
  return uint64_t(0);
}

template <class ELFT> void Writer::writeSectionsMZ() {
  uint8_t *buf = ctx.bufferStart;

  // Use the same physical origin when encoding stack and entry segments that
  // the linker script uses for near-data addresses.
  std::optional<uint64_t> dgroupOrigin = getMZDataSegmentOrigin(ctx);

  uint64_t memoryEnd = 0;
  uint64_t initializedBytes = fileSize - mzHeaderSize;
  for (OutputSection *sec : ctx.outputSections) {
    if (!(sec->flags & SHF_ALLOC) || sec->size == 0)
      continue;
    uint64_t lma = sec->getLMA();
    if (lma + sec->size < lma) {
      ErrAlways(ctx) << "MZ section " << sec->name
                     << " exceeds the load address space";
      return;
    }
    memoryEnd = std::max(memoryEnd, lma + sec->size);
  }

  Symbol *stackEndSymbol = ctx.symtab->find("__stack_end");
  uint64_t stackSegmentOrigin = dgroupOrigin.value_or(0);
  uint64_t stackPointer = 0;
  bool hasExplicitStackEnd = stackEndSymbol && stackEndSymbol->isDefined();
  if (hasExplicitStackEnd) {
    stackPointer = stackEndSymbol->getVA(ctx);
    if (OutputSection *stackSec = stackEndSymbol->getOutputSection()) {
      std::optional<uint64_t> origin = getMZSegmentOrigin(*stackSec);
      if (!origin) {
        ErrAlways(ctx) << "MZ stack section " << stackSec->name
                       << " has a load address below its virtual address";
        return;
      }
      stackSegmentOrigin = *origin;
    }
  } else {
    uint64_t stackSize = 0x1000;
    if (Symbol *sizeSymbol = ctx.symtab->find("__stack_size");
        sizeSymbol && sizeSymbol->isDefined())
      stackSize = sizeSymbol->getVA(ctx);
    if (stackSize > 0x10000) {
      ErrAlways(ctx) << "MZ __stack_size exceeds the 64KB segment limit";
      return;
    }

    uint64_t dgroupEnd = 0;
    for (OutputSection *sec : ctx.outputSections) {
      if (!(sec->flags & SHF_ALLOC) || sec->size == 0)
        continue;
      std::optional<uint64_t> origin = getMZSegmentOrigin(*sec);
      if (origin && *origin == stackSegmentOrigin)
        dgroupEnd = std::max(dgroupEnd, sec->addr + sec->size);
    }
    uint64_t physicalEnd =
        memoryEnd > stackSegmentOrigin ? memoryEnd - stackSegmentOrigin : 0;
    uint64_t stackBase =
        alignTo(std::max(dgroupEnd, physicalEnd), uint64_t(16));
    if (stackBase <= 0x10000 && stackSize <= 0x10000 - stackBase) {
      stackPointer = stackBase + stackSize;
    } else {
      // Legacy flat scripts may use VMAs beyond a near segment. Keep their
      // default stack usable by placing it after the physical image in a
      // separate segment when the inferred DGROUP cannot hold it.
      stackSegmentOrigin = alignTo(memoryEnd, uint64_t(16));
      stackPointer = stackSize;
    }
  }

  if (stackPointer > 0x10000) {
    ErrAlways(ctx) << "MZ __stack_end exceeds the 64KB segment limit";
    return;
  }
  if (stackSegmentOrigin % 16 != 0) {
    ErrAlways(ctx) << "MZ stack segment origin is not paragraph aligned";
    return;
  }
  if (stackSegmentOrigin > 0xffff0) {
    ErrAlways(ctx)
        << "MZ stack segment origin is outside the 16:16 address range";
    return;
  }
  if (stackSegmentOrigin > UINT64_MAX - stackPointer) {
    ErrAlways(ctx) << "MZ stack exceeds the load address space";
    return;
  }
  memoryEnd = std::max(memoryEnd, stackSegmentOrigin + stackPointer);

  uint64_t entryAddr = getEntryAddr(ctx);
  Symbol *entrySymbol = ctx.symtab->find(ctx.arg.entry);
  bool hasDefinedEntrySymbol = entrySymbol && entrySymbol->isDefined();
  OutputSection *entrySection =
      hasDefinedEntrySymbol ? entrySymbol->getOutputSection() : nullptr;
  if (entrySection && !(entrySection->flags & SHF_EXECINSTR)) {
    ErrAlways(ctx) << "MZ entry point is not in an executable section";
    return;
  }
  if (entrySection && (entryAddr < entrySection->addr ||
                       entryAddr - entrySection->addr >= entrySection->size)) {
    ErrAlways(ctx) << "MZ entry point is outside its executable section";
    return;
  }
  if (!entrySection) {
    for (OutputSection *sec : ctx.outputSections) {
      if (sec->size == 0 || !(sec->flags & SHF_EXECINSTR) ||
          entryAddr < sec->addr || entryAddr - sec->addr >= sec->size)
        continue;
      if (entrySection) {
        ErrAlways(ctx) << "MZ entry point matches multiple executable sections";
        return;
      }
      entrySection = sec;
    }
  }
  if (!entrySection) {
    uint64_t numericEntry;
    bool explicitlyAddressed =
        hasDefinedEntrySymbol || to_integer(ctx.arg.entry, numericEntry);
    if (explicitlyAddressed) {
      ErrAlways(ctx) << "MZ entry point is not in an executable section";
      return;
    }
    // Preserve the normal missing-entry warning and fallback behavior: when
    // the requested symbol is absent, use the first code segment with IP 0.
    for (OutputSection *sec : ctx.outputSections)
      if (sec->size > 0 && (sec->flags & SHF_EXECINSTR)) {
        entrySection = sec;
        break;
      }
  }
  uint64_t entrySegmentOrigin = 0;
  if (entrySection) {
    std::optional<uint64_t> origin = getMZSegmentOrigin(*entrySection);
    if (!origin) {
      ErrAlways(ctx) << "MZ entry section " << entrySection->name
                     << " has a load address below its virtual address";
      return;
    }
    entrySegmentOrigin = *origin;
  }
  if (entrySegmentOrigin % 16 != 0) {
    ErrAlways(ctx) << "MZ entry segment origin is not paragraph aligned";
    return;
  }
  if (entrySegmentOrigin > 0xffff0) {
    ErrAlways(ctx)
        << "MZ entry segment origin is outside the 16:16 address range";
    return;
  }

  // Build the MZ header.
  MZHeader hdr = {};
  hdr.signature = 0x5A4D; // 'MZ'
  hdr.headerSize = static_cast<uint16_t>(mzHeaderSize / 16);
  hdr.relocTableOfs = 28;
  hdr.numRelocations = static_cast<uint16_t>(mzRelocations.size());

  uint64_t pages = divideCeil(fileSize, uint64_t(512));
  if (pages > UINT16_MAX) {
    ErrAlways(ctx) << "MZ file needs " << pages
                   << " pages; the header field is 16 bits";
    return;
  }
  hdr.numPages = static_cast<uint16_t>(pages);
  hdr.lastPageSize = static_cast<uint16_t>(fileSize % 512);

  if (entryAddr > UINT16_MAX) {
    ErrAlways(ctx) << "MZ entry point offset 0x" << utohexstr(entryAddr)
                   << " exceeds the 16-bit IP field";
    return;
  }
  hdr.initCS = static_cast<uint16_t>(entrySegmentOrigin / 16);
  hdr.initIP = static_cast<uint16_t>(entryAddr);
  hdr.initSS = static_cast<uint16_t>(stackSegmentOrigin / 16);
  hdr.initSP = static_cast<uint16_t>(stackPointer);

  uint64_t initializedParagraphs = divideCeil(initializedBytes, uint64_t(16));
  uint64_t requiredParagraphs = divideCeil(memoryEnd, uint64_t(16));
  uint64_t minAlloc = requiredParagraphs > initializedParagraphs
                          ? requiredParagraphs - initializedParagraphs
                          : 0;
  if (minAlloc > UINT16_MAX) {
    ErrAlways(ctx) << "MZ image and stack require " << minAlloc
                   << " extra paragraphs; the format limit is 65535";
    return;
  }
  hdr.minAlloc = static_cast<uint16_t>(minAlloc);
  switch (ctx.arg.mzMaxAlloc.kind) {
  case MZMaxAllocKind::Default:
    hdr.maxAlloc = 0xffff;
    break;
  case MZMaxAllocKind::Minimum:
    hdr.maxAlloc = hdr.minAlloc;
    break;
  case MZMaxAllocKind::Value:
    if (ctx.arg.mzMaxAlloc.value < minAlloc) {
      ErrAlways(ctx) << "--mz-maxalloc value " << ctx.arg.mzMaxAlloc.value
                     << " is below the required minimum of " << minAlloc
                     << " paragraphs";
      return;
    }
    hdr.maxAlloc = ctx.arg.mzMaxAlloc.value;
    break;
  }

  // Write the 28-byte fixed header in little-endian.
  write16le(buf + 0, hdr.signature);
  write16le(buf + 2, hdr.lastPageSize);
  write16le(buf + 4, hdr.numPages);
  write16le(buf + 6, hdr.numRelocations);
  write16le(buf + 8, hdr.headerSize);
  write16le(buf + 10, hdr.minAlloc);
  write16le(buf + 12, hdr.maxAlloc);
  write16le(buf + 14, hdr.initSS);
  write16le(buf + 16, hdr.initSP);
  write16le(buf + 18, hdr.checksum);
  write16le(buf + 20, hdr.initIP);
  write16le(buf + 22, hdr.initCS);
  write16le(buf + 24, hdr.relocTableOfs);
  write16le(buf + 26, hdr.overlayNum);

  // Write the MZ relocation table entries right after the fixed header.
  // Each entry is 4 bytes: (offset:u16, segment:u16).
  // The DOS loader adds the actual load segment to the 16-bit word at each
  // location specified by these entries.
  uint8_t *relocBuf = buf + 28;
  for (const auto &[offset, segment] : mzRelocations) {
    write16le(relocBuf + 0, offset);
    write16le(relocBuf + 2, segment);
    relocBuf += 4;
  }
  // Remaining bytes between end of reloc table and mzHeaderSize are zero
  // (buffer is already zero-initialized).

  // Write sections after the header.
  parallel::TaskGroup tg;
  for (OutputSection *sec : ctx.outputSections)
    if (sec->flags & SHF_ALLOC)
      sec->writeTo<ELFT>(ctx, ctx.bufferStart + sec->offset, tg);
}

// ELKS a.out header size in bytes.
static constexpr uint64_t elksHeaderSize = 32;

void Writer::assignFileOffsetsELKS() {
  // ELKS a.out header is 32 bytes, followed by text, then data.
  auto needsOffset = [](OutputSection &sec) {
    return sec.type != SHT_NOBITS && (sec.flags & SHF_ALLOC) && sec.size > 0;
  };

  // Compute minimum LMA so sections are laid out relative to it.
  uint64_t minAddr = UINT64_MAX;
  for (OutputSection *sec : ctx.outputSections)
    if (needsOffset(*sec)) {
      sec->offset = sec->getLMA();
      minAddr = std::min(minAddr, sec->offset);
    }

  // Place sections after the ELKS header.
  fileSize = elksHeaderSize;
  for (OutputSection *sec : ctx.outputSections)
    if (needsOffset(*sec)) {
      sec->offset = (sec->offset - minAddr) + elksHeaderSize;
      fileSize = std::max(fileSize, sec->offset + sec->size);
    }
}

template <class ELFT> void Writer::writeSectionsELKS() {
  uint8_t *buf = ctx.bufferStart;

  // Gather sizes for .text, .data, .bss by scanning output sections.
  uint64_t textSize = 0, dataSize = 0, bssSize = 0;
  for (OutputSection *sec : ctx.outputSections) {
    if (!(sec->flags & SHF_ALLOC) || sec->size == 0)
      continue;
    if (sec->type == SHT_NOBITS) {
      bssSize += sec->size;
    } else if (sec->flags & SHF_EXECINSTR) {
      textSize += sec->size;
    } else {
      dataSize += sec->size;
    }
  }

  // Compute entry point relative to text segment base.
  uint64_t entryAddr = getEntryAddr(ctx);
  // Find base address of text (first executable alloc section).
  uint64_t textBase = 0;
  for (OutputSection *sec : ctx.outputSections) {
    if ((sec->flags & SHF_ALLOC) && (sec->flags & SHF_EXECINSTR) &&
        sec->size > 0) {
      textBase = sec->addr;
      break;
    }
  }

  if (textSize > UINT16_MAX || dataSize > UINT16_MAX ||
      bssSize > UINT16_MAX) {
    ErrAlways(ctx) << "ELKS text/data/bss segment exceeds the 64KB format limit";
    return;
  }
  if (entryAddr < textBase || entryAddr - textBase > UINT16_MAX) {
    ErrAlways(ctx) << "ELKS entry point is outside the 16-bit text segment";
    return;
  }
  uint64_t totalMemory = textSize + dataSize + bssSize;
  if (totalMemory > UINT16_MAX) {
    ErrAlways(ctx) << "ELKS total memory exceeds the 16-bit chmem field";
    return;
  }

  // Write the ELKS a.out header (32 bytes, little-endian).
  //   uint32_t type        = 0x0301  (normal ELKS executable)
  //   uint8_t  hlen        = 32
  //   uint8_t  reserved    = 0
  //   uint16_t version     = 1
  //   uint16_t tseg        = text segment size
  //   uint16_t dseg        = data segment size
  //   uint16_t bseg        = bss segment size
  //   uint16_t entry       = entry point offset in text
  //   uint16_t chmem       = total memory (text+data+bss)
  //   uint16_t minstack    = 0
  //   uint32_t syms        = 0
  write32le(buf + 0, 0x0301);           // type
  buf[4] = 32;                          // hlen
  buf[5] = 0;                           // reserved
  write16le(buf + 6, 1);                // version
  write16le(buf + 8, static_cast<uint16_t>(textSize));   // tseg
  write16le(buf + 10, static_cast<uint16_t>(dataSize));  // dseg
  write16le(buf + 12, static_cast<uint16_t>(bssSize));   // bseg
  write16le(buf + 14, static_cast<uint16_t>(entryAddr - textBase)); // entry
  write16le(buf + 16, static_cast<uint16_t>(totalMemory)); // chmem
  write16le(buf + 18, 0);               // minstack
  write32le(buf + 20, 0);               // syms
  // Bytes 24-31 are padding (zero-initialized by FileOutputBuffer).

  // Write sections after the header.
  parallel::TaskGroup tg;
  for (OutputSection *sec : ctx.outputSections)
    if (sec->flags & SHF_ALLOC)
      sec->writeTo<ELFT>(ctx, ctx.bufferStart + sec->offset, tg);
}

void Writer::assignFileOffsetsOMF() {
  // OMF output is written entirely by writeSectionsOMF() using the OMFWriter.
  // We don't use the normal file offset / mmap approach.  Instead, we set
  // fileSize to 1 (the minimum to make openFile() succeed) and then
  // writeSectionsOMF() writes directly to the output path via raw_fd_ostream,
  // replacing the mmap'd file.
  //
  // We still need sections to have their addresses assigned (already done by
  // assignAddresses), but file offsets are not meaningful for OMF.
  fileSize = 1;
}

template <class ELFT> void Writer::writeSectionsOMF() {
  using namespace llvm::object::omf;

  OMFWriter omf;

  // Module name from output file name.
  omf.setModuleName(ctx.arg.outputFile);

  // Map from OutputSection* to OMF segment index (1-based).
  DenseMap<const OutputSection *, unsigned> secToSegIdx;

  // Add segments for allocatable output sections.
  for (OutputSection *osec : ctx.outputSections) {
    if (!(osec->flags & SHF_ALLOC) || osec->size == 0)
      continue;

    // Determine class name from section flags.
    StringRef className = "DATA";
    if (osec->flags & SHF_EXECINSTR)
      className = "CODE";
    else if (osec->type == SHT_NOBITS)
      className = "BSS";

    // Determine alignment.
    uint8_t alignment = SEGATTR_PARA; // default 16-byte
    if (osec->addralign <= 1)
      alignment = SEGATTR_BYTE;
    else if (osec->addralign <= 2)
      alignment = SEGATTR_WORD;
    else if (osec->addralign <= 4)
      alignment = SEGATTR_DWORD;
    else if (osec->addralign <= 16)
      alignment = SEGATTR_PARA;
    else
      alignment = SEGATTR_PAGE;

    if (osec->size > 0x10000) {
      ErrAlways(ctx) << "OMF section " << osec->name
                     << " exceeds the 64KB 16-bit segment limit";
      return;
    }

    unsigned segIdx;
    if (osec->type == SHT_NOBITS) {
      segIdx = omf.addUninitializedSegment(osec->name, className, osec->size,
                                           alignment, SEGCOMB_PUBLIC);
    } else {
      SmallVector<uint8_t, 0> sectionBuf(osec->size, 0);
      {
        parallel::TaskGroup tg;
        osec->writeTo<ELFT>(ctx, sectionBuf.data(), tg);
      }
      segIdx = omf.addSegment(osec->name, className, sectionBuf, alignment,
                              SEGCOMB_PUBLIC);
    }
    secToSegIdx[osec] = segIdx;
  }

  // Add DGROUP containing data/bss segments (conventional for DOS small model).
  SmallVector<unsigned, 4> dgroupSegs;
  for (OutputSection *osec : ctx.outputSections) {
    if (!(osec->flags & SHF_ALLOC) || osec->size == 0)
      continue;
    if (!(osec->flags & SHF_EXECINSTR)) {
      auto it = secToSegIdx.find(osec);
      if (it != secToSegIdx.end())
        dgroupSegs.push_back(it->second);
    }
  }
  unsigned dgroupIdx = 0;
  if (!dgroupSegs.empty())
    dgroupIdx = omf.addGroup("DGROUP", dgroupSegs);

  // Map from Symbol* to external index for EXTDEF references.
  DenseMap<const Symbol *, unsigned> symToExtIdx;

  // Collect external symbols from relocations.
  for (OutputSection *osec : ctx.outputSections) {
    if (!(osec->flags & SHF_ALLOC))
      continue;
    for (SectionCommand *cmd : osec->commands) {
      auto *isd = dyn_cast<InputSectionDescription>(cmd);
      if (!isd)
        continue;
      for (InputSection *isec : isd->sections) {
        for (const Relocation &rel : isec->relocs()) {
          if (!rel.sym || !rel.sym->isUndefined())
            continue;
          if (symToExtIdx.count(rel.sym))
            continue;
          unsigned extIdx = omf.addExternalSymbol(rel.sym->getName());
          symToExtIdx[rel.sym] = extIdx;
        }
      }
    }
  }

  // Add public symbols (global defined symbols).
  for (Symbol *sym : ctx.symtab->getSymbols()) {
    auto *d = dyn_cast<Defined>(sym);
    if (!d || !d->isGlobal())
      continue;
    OutputSection *osec = d->getOutputSection();
    if (!osec)
      continue;
    auto it = secToSegIdx.find(osec);
    if (it == secToSegIdx.end())
      continue;
    unsigned segIdx = it->second;

    // Determine if this segment is in DGROUP.
    unsigned grpIdx = 0;
    if (dgroupIdx) {
      for (unsigned dsi : dgroupSegs) {
        if (dsi == segIdx) {
          grpIdx = dgroupIdx;
          break;
        }
      }
    }

    uint64_t symbolOffset = d->getVA(ctx) - osec->addr;
    if (symbolOffset > UINT16_MAX) {
      ErrAlways(ctx) << "OMF public symbol " << d->getName()
                     << " has an offset that exceeds 16 bits";
      return;
    }
    omf.addPublicSymbol(d->getName(), segIdx,
                        static_cast<uint16_t>(symbolOffset), grpIdx);
  }

  // Add fixups from relocations.
  for (OutputSection *osec : ctx.outputSections) {
    if (!(osec->flags & SHF_ALLOC))
      continue;
    auto secIt = secToSegIdx.find(osec);
    if (secIt == secToSegIdx.end())
      continue;
    unsigned segIdx = secIt->second;

    for (SectionCommand *cmd : osec->commands) {
      auto *isd = dyn_cast<InputSectionDescription>(cmd);
      if (!isd)
        continue;
      for (InputSection *isec : isd->sections) {
        for (const Relocation &rel : isec->relocs()) {
          uint64_t dataOffset = isec->outSecOff + rel.offset;
          if (dataOffset > UINT16_MAX) {
            ErrAlways(ctx) << "OMF fixup offset in section " << osec->name
                           << " exceeds 16 bits";
            return;
          }
          WriterFixup fix = {};
          fix.segIndex = segIdx;
          fix.dataOffset = static_cast<uint16_t>(dataOffset);
          fix.displacement = 0;
          fix.selfRelative = false;

          if (rel.sym && rel.sym->isUndefined()) {
            // External reference.
            auto extIt = symToExtIdx.find(rel.sym);
            if (extIt == symToExtIdx.end())
              continue;
            fix.targetMethod = FIXTGT_EXTIDX_NODISP;
            fix.targetIndex = extIt->second;
          } else if (rel.sym) {
            // Reference to a defined symbol: target = its segment.
            auto *d = dyn_cast<Defined>(rel.sym);
            if (!d)
              continue;
            OutputSection *targetSec = d->getOutputSection();
            if (!targetSec)
              continue;
            auto tgtIt = secToSegIdx.find(targetSec);
            if (tgtIt == secToSegIdx.end())
              continue;
            fix.targetMethod = FIXTGT_SEGIDX_NODISP;
            fix.targetIndex = tgtIt->second;
          } else {
            continue;
          }

          // Determine the OMF fixup kind from the active GNU IA-16
          // relocation namespace. The old private R_IA16_* values collide
          // numerically with unrelated i386 relocations under EM_386.
          if (rel.type == R_386_SEG16 || rel.type == R_386_SEGRELATIVE) {
            fix.locationType = FIXLOC_BASE; // 16-bit segment
          } else if (rel.type == R_386_16) {
            fix.locationType = FIXLOC_OFFSET16; // 16-bit offset
          } else if (rel.type == R_386_PC16) {
            fix.locationType = FIXLOC_OFFSET16;
            fix.selfRelative = true;
          } else if (rel.type == R_386_8 || rel.type == R_386_PC8) {
            fix.locationType = FIXLOC_LOBYTE;
            fix.selfRelative = rel.type == R_386_PC8;
          } else {
            ErrAlways(ctx) << "cannot represent relocation " << rel.type
                           << " in 16-bit OMF output";
            return;
          }

          omf.addFixup(fix);
        }
      }
    }
  }

  // Set entry point if _start is defined.
  if (auto *startSym = dyn_cast_or_null<Defined>(ctx.symtab->find("_start"))) {
    OutputSection *osec = startSym->getOutputSection();
    if (osec) {
      auto it = secToSegIdx.find(osec);
      if (it != secToSegIdx.end()) {
        uint64_t entryOffset = startSym->getVA(ctx) - osec->addr;
        if (entryOffset > UINT16_MAX) {
          ErrAlways(ctx) << "OMF entry point offset exceeds 16 bits";
          return;
        }
        omf.setEntryPoint(it->second,
                          static_cast<uint16_t>(entryOffset));
      }
    }
  }

  // OMF uses its record writer instead of the mmap'd buffer. Match the normal
  // writer's -o - handling by using the caller-provided output stream.
  if (ctx.arg.outputFile == "-") {
    if (Error e = omf.write(ctx.e.outs()))
      ErrAlways(ctx) << "OMF write failed: " << toString(std::move(e));
    return;
  }
  {
    std::error_code ec;
    raw_fd_ostream outFile(ctx.arg.outputFile, ec);
    if (ec) {
      ErrAlways(ctx) << "cannot open " << ctx.arg.outputFile << ": "
                     << ec.message();
      return;
    }
    if (Error e = omf.write(outFile)) {
      ErrAlways(ctx) << "OMF write failed: " << toString(std::move(e));
      return;
    }
  }
}

// --- NE (New Executable) output format ---
//
// NE output structure:
//   MZ DOS stub (prints "This program requires Windows")
//   NE header at paragraph boundary
//   Segment table
//   Resident name table (module name only)
//   Entry table
//   Code/data segments

// Tiny MZ DOS stub that prints a message and exits.
static const uint8_t NEDosStub[] = {
  // MZ header (64 bytes to hold e_lfanew at 0x3C)
  'M', 'Z',                   // 0x00: signature
  0x90, 0x00,                 // 0x02: last page size (144 bytes)
  0x01, 0x00,                 // 0x04: 1 page
  0x00, 0x00,                 // 0x06: no relocations
  0x04, 0x00,                 // 0x08: header size = 4 paragraphs (64 bytes)
  0x00, 0x00,                 // 0x0A: minAlloc
  0xFF, 0xFF,                 // 0x0C: maxAlloc
  0x00, 0x00,                 // 0x0E: initSS
  0x40, 0x00,                 // 0x10: initSP
  0x00, 0x00,                 // 0x12: checksum
  0x00, 0x00,                 // 0x14: initIP = 0 (start of stub code)
  0x00, 0x00,                 // 0x16: initCS = 0
  0x40, 0x00,                 // 0x18: relocation table at 0x40
  0x00, 0x00,                 // 0x1A: overlay number
  // Reserved words (0x1C..0x3B)
  0,0,0,0, 0,0,0,0, 0,0,0,0, 0,0,0,0,
  0,0,0,0, 0,0,0,0, 0,0,0,0, 0,0,0,0,
  // 0x3C: e_lfanew - will be patched to point to NE header
  0x00, 0x00, 0x00, 0x00,
  // 0x40: stub code starts here (DOS stub program)
  0x0E,                       // push cs
  0x1F,                       // pop ds
  0xBA, 0x0E, 0x00,           // mov dx, offset message (0x0E from cs)
  0xB4, 0x09,                 // mov ah, 09h
  0xCD, 0x21,                 // int 21h
  0xB8, 0x01, 0x4C,           // mov ax, 4C01h
  0xCD, 0x21,                 // int 21h
  // message at offset 0x0E from code start (0x4E from file start):
  'T','h','i','s',' ','p','r','o','g','r','a','m',' ',
  'r','e','q','u','i','r','e','s',' ',
  'M','i','c','r','o','s','o','f','t',' ',
  'W','i','n','d','o','w','s','.','\r','\n','$',
};

void Writer::assignFileOffsetsNE() {
  if (!ctx.arg.isIA16) {
    ErrAlways(ctx) << "NE output requires IA-16 input or -m elf_ia16";
    return;
  }
  auto needsOffset = [](OutputSection &sec) {
    return sec.type != SHT_NOBITS && (sec.flags & SHF_ALLOC) && sec.size > 0;
  };

  // Windows InitTask owns the first 16 bytes of every instance data segment.
  constexpr uint64_t instanceSize = IA16NEInstanceSize;
  uint64_t dataEnd = 0, dataFileEnd = 0;
  neDataBase = UINT64_MAX;
  for (OutputSection *sec : ctx.outputSections) {
    if (!(sec->flags & SHF_ALLOC) || (sec->flags & SHF_EXECINSTR) || !sec->size)
      continue;
    if (!neDataSection)
      neDataSection = sec;
    neDataBase = std::min(neDataBase, sec->addr);
    dataEnd = std::max(dataEnd, sec->addr + sec->size);
    if (sec->type != SHT_NOBITS)
      dataFileEnd = std::max(dataFileEnd, sec->addr + sec->size);
  }
  if (!neDataSection) {
    neEmptyDataSection = std::make_unique<OutputSection>(
        ctx, ".ne.autodata", SHT_NOBITS, SHF_ALLOC | SHF_WRITE);
    neDataSection = neEmptyDataSection.get();
    neDataBase = 0;
    dataEnd = 0;
  }
  if (neDataSection) {
    neDataSize = instanceSize + dataEnd - neDataBase;
    neDataFileSize = instanceSize +
                     (dataFileEnd ? dataFileEnd - neDataBase : 0);
    if (neDataSize > 65536 || neDataSize + 0x2000 > 65536) {
      ErrAlways(ctx) << "NE automatic data, heap and stack exceed 64KB";
      return;
    }
  }

  DenseMap<OutputSection *, unsigned> segmentIndices;
  unsigned nextSegment = 1;
  for (OutputSection *sec : ctx.outputSections)
    if (needsOffset(*sec) && (sec->flags & SHF_EXECINSTR))
      segmentIndices[sec] = nextSegment++;
  if (neDataSection)
    for (OutputSection *sec : ctx.outputSections)
      if ((sec->flags & SHF_ALLOC) && !(sec->flags & SHF_EXECINSTR) &&
          sec->size)
        segmentIndices[sec] = nextSegment;

  StringMap<uint16_t> moduleIndices, nameOffsets;
  auto addName = [&](StringRef name) -> uint16_t {
    if (auto it = nameOffsets.find(name); it != nameOffsets.end())
      return it->second;
    if (neNames.size() + 1 + name.size() > UINT16_MAX) {
      ErrAlways(ctx) << "NE imported names exceed the 16-bit offset limit";
      return 0;
    }
    uint16_t off = neNames.size();
    neNames.push_back(name.size());
    neNames.append(name.bytes_begin(), name.bytes_end());
    nameOffsets.try_emplace(name, off);
    return off;
  };
  for (OutputSection *osec : ctx.outputSections) {
    if (!needsOffset(*osec))
      continue;
    for (SectionCommand *cmd : osec->commands) {
      auto *isd = dyn_cast<InputSectionDescription>(cmd);
      if (!isd)
        continue;
      for (InputSection *isec : isd->sections) {
        ArrayRef<Relocation> rels = isec->relocs();
        for (size_t i = 0; i < rels.size(); ++i) {
          const Relocation &r = rels[i];
          if (!r.sym)
            continue;
          if ((r.type == R_386_PC8 || r.type == R_386_PC16 ||
               r.type == R_386_PC32) &&
              r.sym->getOutputSection() != osec) {
            ErrAlways(ctx) << "NE PC-relative relocation crosses code segments";
            continue;
          }
          if (r.sym->isDefined() && r.type == R_386_16 && i + 2 < rels.size() &&
              rels[i + 1].type == R_386_SUB16 &&
              rels[i + 1].offset == r.offset && rels[i + 1].sym &&
              rels[i + 1].addend == 0 &&
              rels[i + 1].sym->getName() == (r.sym->getName() + "!").str() &&
              rels[i + 2].type == R_386_SEG16 &&
              rels[i + 2].offset == r.offset + 2 && rels[i + 2].sym &&
              isIA16SegelfSelectorFor(*r.sym, *rels[i + 1].sym,
                                      *rels[i + 2].sym)) {
            OutputSection *targetSec = r.sym->getOutputSection();
            auto targetSegment = segmentIndices.find(targetSec);
            uint64_t source = isec->outSecOff + r.offset;
            if (!(osec->flags & SHF_EXECINSTR))
              source += instanceSize + osec->addr - neDataBase;
            if (!targetSec || targetSegment == segmentIndices.end() ||
                targetSegment->second >= 255 || source + 4 > 65536 ||
                isec->outSecOff + r.offset + 4 > osec->size ||
                rels[i + 2].addend != 0 || r.addend < INT16_MIN ||
                r.addend > UINT16_MAX) {
              ErrAlways(ctx)
                  << "cannot represent NE internal far pointer to " << r.sym;
              i += 2;
              continue;
            }
            uint64_t base = (targetSec->flags & SHF_EXECINSTR) ? targetSec->addr
                                                               : neDataBase;
            uint64_t offset =
                r.sym->getVA(ctx) - base +
                ((targetSec->flags & SHF_EXECINSTR) ? 0 : instanceSize);
            if (offset > UINT16_MAX) {
              ErrAlways(ctx) << "NE internal target offset exceeds 16 bits";
              i += 2;
              continue;
            }
            auto &fixups =
                neFixups[(osec->flags & SHF_EXECINSTR) ? osec : neDataSection];
            if (fixups.size() == UINT16_MAX)
              ErrAlways(ctx) << "NE segment fixup count exceeds 65535";
            else
              fixups.push_back({static_cast<uint16_t>(source),
                                static_cast<uint16_t>(targetSegment->second),
                                static_cast<uint16_t>(offset), 3, 0,
                                r.addend});
            i += 2;
            continue;
          }
          if (r.sym->isDefined() && r.type == R_386_16 &&
              i + 1 < rels.size() && rels[i + 1].type == R_386_SUB16 &&
              rels[i + 1].offset == r.offset) {
            if (rels[i + 1].sym && rels[i + 1].addend == 0 &&
                rels[i + 1].sym->getName() == (r.sym->getName() + "!").str() &&
                r.sym->getOutputSection()) {
              ++i;
              continue;
            }
            ErrAlways(ctx) << "unsupported NE segmented relocation for "
                           << r.sym;
            continue;
          }
          StringRef selectorName = r.sym->getName();
          StringRef selectorBase = selectorName.ends_with("!")
                                       ? selectorName.drop_back()
                                       : selectorName;
          bool importedSelector =
              r.sym->isUndefined() && ctx.arg.neImports.contains(selectorBase);
          if ((r.type == R_386_SEG16 || r.type == R_386_SEGRELATIVE) &&
              !importedSelector) {
            Symbol *target = r.sym;
            if (target->isUndefined() && selectorName.ends_with("!") &&
                !target->isLocal())
              target = ctx.symtab->find(selectorBase);
            OutputSection *targetSec =
                target ? target->getOutputSection() : nullptr;
            if (auto *d = dyn_cast_or_null<Defined>(target)) {
              if (d->section && d->section->name().ends_with("!")) {
                targetSec = nullptr;
                for (InputSection *primary :
                     getIA16SegelfPrimarySections(*d->section)) {
                  OutputSection *candidate = primary->getOutputSection();
                  if (candidate && (!targetSec || targetSec == candidate))
                    targetSec = candidate;
                  else if (candidate) {
                    targetSec = nullptr;
                    break;
                  }
                }
              }
            }
            auto targetSegment = segmentIndices.find(targetSec);
            uint64_t source = isec->outSecOff + r.offset;
            if (!(osec->flags & SHF_EXECINSTR))
              source += instanceSize + osec->addr - neDataBase;
            if (!targetSec || targetSegment == segmentIndices.end() ||
                targetSegment->second >= 255 || source + 2 > 65536 ||
                isec->outSecOff + r.offset + 2 > osec->size ||
                r.addend % 16 != 0 || r.addend < INT16_MIN ||
                r.addend > UINT16_MAX) {
              ErrAlways(ctx)
                  << "cannot represent NE selector relocation for " << r.sym;
              continue;
            }
            auto &fixups =
                neFixups[(osec->flags & SHF_EXECINSTR) ? osec : neDataSection];
            if (fixups.size() == UINT16_MAX)
              ErrAlways(ctx) << "NE segment fixup count exceeds 65535";
            else
              fixups.push_back({static_cast<uint16_t>(source),
                                static_cast<uint16_t>(targetSegment->second), 0,
                                2, 0, r.addend});
            continue;
          }
          if (!r.sym->isUndefined())
            continue;
          StringRef name = r.sym->getName();
          StringRef base = name.ends_with("!") ? name.drop_back() : name;
          auto imp = ctx.arg.neImports.find(base);
          if (imp == ctx.arg.neImports.end())
            continue;
          bool pair = r.type == R_386_16 && name == base &&
                      i + 2 < rels.size() && rels[i + 1].type == R_386_SUB16 &&
                      rels[i + 1].offset == r.offset && rels[i + 1].sym &&
                      rels[i + 1].addend == 0 &&
                      rels[i + 1].sym->getName() == (base + "!").str() &&
                      rels[i + 2].type == R_386_SEG16 &&
                      rels[i + 2].offset == r.offset + 2 &&
                      rels[i + 2].sym == rels[i + 1].sym &&
                      rels[i + 2].addend == 0;
          if (!pair && (r.type != R_386_16 && r.type != R_386_SEG16 &&
                        r.type != R_386_SEGRELATIVE)) {
            ErrAlways(ctx) << "unsupported NE import relocation for " << base;
            continue;
          }
          unsigned width = pair ? 4 : 2;
          uint8_t type = pair ? 3 : r.type == R_386_16 ? 5 : 2;
          if (r.addend < INT16_MIN || r.addend > UINT16_MAX) {
            ErrAlways(ctx) << "NE import addend exceeds 16 bits for " << base;
            continue;
          }
          if (type == 2 && r.addend % 16 != 0) {
            ErrAlways(ctx) << "NE selector addend is not paragraph aligned for "
                           << base;
            continue;
          }
          uint64_t sectionSource = isec->outSecOff + r.offset;
          uint64_t source = sectionSource;
          if (!(osec->flags & SHF_EXECINSTR))
            source += instanceSize + osec->addr - neDataBase;
          if (sectionSource + width > osec->size || source + width > 65536) {
            ErrAlways(ctx) << "NE import fixup exceeds section " << osec->name;
            if (pair)
              i += 2;
            continue;
          }
          const Config::NEImport &entry = imp->second;
          auto [mod, inserted] = moduleIndices.try_emplace(entry.module, 0);
          if (inserted) {
            if (neModules.size() == UINT16_MAX) {
              ErrAlways(ctx) << "NE module reference count exceeds 65535";
              if (pair)
                i += 2;
              continue;
            }
            neModules.push_back(addName(entry.module));
            mod->second = neModules.size();
          }
          uint16_t target = entry.ordinal ? entry.ordinal : addName(entry.name);
          auto &fixups =
              neFixups[(osec->flags & SHF_EXECINSTR) ? osec : neDataSection];
          if (fixups.size() == UINT16_MAX)
            ErrAlways(ctx) << "NE segment fixup count exceeds 65535";
          else
            fixups.push_back(
                {static_cast<uint16_t>(source), mod->second, target, type,
                 static_cast<uint8_t>(entry.ordinal ? 1 : 2), r.addend});
          if (pair)
            i += 2;
        }
      }
    }
  }

  for (auto &entry : neFixups) {
    SmallVector<NEFixup, 0> sorted(entry.second.begin(), entry.second.end());
    llvm::sort(sorted, [](const NEFixup &a, const NEFixup &b) {
      return a.source < b.source;
    });
    for (size_t i = 1; i < sorted.size(); ++i)
      if (unsigned(sorted[i - 1].source) +
              (sorted[i - 1].type == 3 ? 4 : 2) >
          sorted[i].source) {
        ErrAlways(ctx) << "overlapping NE fixups in section " << entry.first->name;
        break;
      }
  }

  // Count code and data segments.
  unsigned numSegments = 0;
  for (OutputSection *sec : ctx.outputSections)
    if (needsOffset(*sec) && (sec->flags & SHF_EXECINSTR)) {
      if (sec->size > 65536) {
        ErrAlways(ctx) << "NE section " << sec->name
                       << " exceeds the 64KB segment limit";
        return;
      }
      ++numSegments;
    }
  if (neDataSection)
    ++numSegments;
  if (numSegments > UINT16_MAX) {
    ErrAlways(ctx) << "NE segment count exceeds 65535";
    return;
  }
  if (numSegments == 0)
    numSegments = 1;

  // Layout:
  //   [MZ stub] aligned to 16 bytes
  //   [NE header] 64 bytes
  //   [Segment table] numSegments * 8 bytes
  //   [Resident name table] module name + terminator
  //   [Entry table] minimal (1 byte terminator)
  //   padding to sector boundary (512 bytes)
  //   [Segments]

  uint64_t mzStubSize = alignTo(sizeof(NEDosStub), 16);
  uint64_t neHeaderOffset = mzStubSize;
  uint64_t segTableSize = numSegments * 8;
  uint64_t resNameTableSize = 1 + 6 + 2 + 1; // "\x06MODULE\x00\x00\x00"
  uint64_t entryTableSize = 1;
  uint64_t headerEnd = neHeaderOffset + 64 + segTableSize + 4 +
                       resNameTableSize + neModules.size() * 2 +
                       neNames.size() + entryTableSize;
  if (headerEnd - neHeaderOffset > UINT16_MAX) {
    ErrAlways(ctx) << "NE header tables exceed the 16-bit offset limit";
    return;
  }

  // Segment table file offsets are expressed in 16-byte units.
  uint64_t segmentDataStart = alignTo(headerEnd, 16);

  // Lay out segments sequentially.
  uint64_t currentOffset = segmentDataStart;
  for (OutputSection *sec : ctx.outputSections) {
    if (!needsOffset(*sec) || !(sec->flags & SHF_EXECINSTR))
      continue;
    if (currentOffset / 16 > UINT16_MAX) {
      ErrAlways(ctx) << "NE section " << sec->name
                     << " exceeds the segment file offset limit";
      return;
    }
    sec->offset = currentOffset;
    uint64_t fixupSize = neFixups.count(sec) ? 2 + neFixups[sec].size() * 8 : 0;
    currentOffset = alignTo(currentOffset + sec->size + fixupSize, 16);
  }
  if (neDataSection && neDataFileSize) {
    if (currentOffset / 16 > UINT16_MAX) {
      ErrAlways(ctx)
          << "NE automatic data exceeds the segment file offset limit";
      return;
    }
    neDataOffset = currentOffset;
    for (OutputSection *sec : ctx.outputSections)
      if ((sec->flags & SHF_ALLOC) && !(sec->flags & SHF_EXECINSTR))
        sec->offset = neDataOffset + instanceSize + sec->addr - neDataBase;
    uint64_t fixupSize = neFixups.count(neDataSection)
                             ? 2 + neFixups[neDataSection].size() * 8
                             : 0;
    currentOffset = alignTo(currentOffset + neDataFileSize + fixupSize, 16);
  }

  fileSize = currentOffset;
}

template <class ELFT> void Writer::writeSectionsNE() {
  uint8_t *buf = ctx.bufferStart;

  auto needsOffset = [](OutputSection &sec) {
    return sec.type != SHT_NOBITS && (sec.flags & SHF_ALLOC) && sec.size > 0;
  };

  // Write the MZ DOS stub.
  memcpy(buf, NEDosStub, sizeof(NEDosStub));

  uint64_t mzStubSize = alignTo(sizeof(NEDosStub), 16);
  uint64_t neHeaderOffset = mzStubSize;

  // Patch e_lfanew to point to NE header.
  write32le(buf + 0x3C, neHeaderOffset);

  // Collect segments in order: code first, then data.
  SmallVector<OutputSection *, 8> codeSegs;
  for (OutputSection *sec : ctx.outputSections) {
    if (needsOffset(*sec) && (sec->flags & SHF_EXECINSTR))
      codeSegs.push_back(sec);
  }

  SmallVector<OutputSection *, 16> allSegs;
  allSegs.append(codeSegs.begin(), codeSegs.end());
  if (neDataSection)
    allSegs.push_back(neDataSection);

  unsigned numSegments = allSegs.size();
  if (numSegments == 0)
    numSegments = 1;

  uint64_t segTableOffset = neHeaderOffset + 64;
  uint64_t segTableSize = numSegments * 8;
  uint64_t resourceTableOffset = segTableOffset + segTableSize;
  uint64_t resNameTableOffset = resourceTableOffset + 4;
  uint64_t resNameTableSize = 1 + 6 + 2 + 1;
  uint64_t moduleTableOffset = resNameTableOffset + resNameTableSize;
  uint64_t namesTableOffset = moduleTableOffset + neModules.size() * 2;
  uint64_t entryTableOffset = namesTableOffset + neNames.size();
  uint64_t entryTableSize = 1;

  // Compute entry point.
  uint64_t entryAddr = getEntryAddr(ctx);
  uint16_t entryCS = 0; // 1-based segment number
  uint16_t entryIP = 0;
  for (auto [index, sec] : llvm::enumerate(codeSegs)) {
    if (entryAddr >= sec->addr && entryAddr - sec->addr < sec->size) {
      entryCS = index + 1;
      entryIP = entryAddr - sec->addr;
      break;
    }
  }
  if (!entryCS && !codeSegs.empty()) {
    ErrAlways(ctx) << "NE entry point is outside the code segments";
    return;
  }

  // Match the paragraph-aligned file offsets assigned above.
  uint16_t alignShift = 4;

  // Write the NE header (64 bytes at neHeaderOffset).
  uint8_t *ne = buf + neHeaderOffset;
  write16le(ne + 0x00, 0x454E);            // 'NE' signature
  ne[0x02] = 5;                             // linker version
  ne[0x03] = 0;                             // linker revision
  write16le(ne + 0x04,                      // entry table offset (from NE header)
            entryTableOffset - neHeaderOffset);
  write16le(ne + 0x06, entryTableSize);     // entry table size
  write32le(ne + 0x08, 0);                  // CRC
  uint16_t autoDataSeg =
      !neDataSection ? 0 : static_cast<uint16_t>(codeSegs.size() + 1);
  write16le(ne + 0x0C,
            autoDataSeg ? 0x0302 : 0x0300); // Windows API, MULTIPLEDATA
  write16le(ne + 0x0E, autoDataSeg);       // auto data segment number
  write16le(ne + 0x10, 0x1000);            // initial heap size
  write16le(ne + 0x12, 0x1000);            // initial stack size
  write16le(ne + 0x14, entryIP);           // CS:IP (IP)
  write16le(ne + 0x16, entryCS);           // CS:IP (CS, 1-based)
  write16le(ne + 0x18, 0);                 // SS:SP (SP)
  write16le(ne + 0x1A, autoDataSeg);       // SS:SP (SS)
  write16le(ne + 0x1C, numSegments);       // segment table entries
  write16le(ne + 0x1E, neModules.size());  // module reference count
  write16le(ne + 0x20, 0);                 // non-resident name table size
  write16le(ne + 0x22,                     // segment table offset (from NE)
            segTableOffset - neHeaderOffset);
  write16le(ne + 0x24, // resource table offset (= resident name = empty)
            resourceTableOffset - neHeaderOffset);
  write16le(ne + 0x26,                     // resident name table offset (from NE)
            resNameTableOffset - neHeaderOffset);
  write16le(ne + 0x28, // module reference table offset
            moduleTableOffset - neHeaderOffset);
  write16le(ne + 0x2A, // imported names table offset
            namesTableOffset - neHeaderOffset);
  write32le(ne + 0x2C, 0);                // non-resident name table offset
  write16le(ne + 0x30, 0);                // moveable entry count
  write16le(ne + 0x32, alignShift);        // sector alignment shift
  write16le(ne + 0x34, 0);                // resource segment count
  ne[0x36] = 0x02;                         // target OS: Windows
  ne[0x37] = 0;                            // additional flags
  write16le(ne + 0x3e, 0x030a);            // expected Windows 3.1

  // Write segment table entries.
  uint8_t *segTab = buf + segTableOffset;
  for (unsigned i = 0; i < allSegs.size(); ++i) {
    OutputSection *sec = allSegs[i];
    bool data = sec == neDataSection;
    uint16_t fileSector =
        data ? (neDataOffset >> alignShift) : (sec->offset >> alignShift);
    // Zero represents exactly 65536 bytes in an NE segment entry.
    uint16_t length = static_cast<uint16_t>(data ? neDataFileSize : sec->size);
    uint16_t flags = 0;
    if (!(sec->flags & SHF_EXECINSTR))
      flags |= 0x0001; // DATA segment
    flags |= 0x0040;   // PRELOAD
    if (neFixups.count(sec))
      flags |= 0x0100; // relocation records follow segment data
    uint16_t minAlloc = data ? static_cast<uint16_t>(neDataSize) : length;

    write16le(segTab + i * 8 + 0, fileSector);
    write16le(segTab + i * 8 + 2, length);
    write16le(segTab + i * 8 + 4, flags);
    write16le(segTab + i * 8 + 6, minAlloc);
  }

  // Write resident name table (module name).
  uint8_t *rnt = buf + resNameTableOffset;
  rnt[0] = 6;                              // length of "MODULE"
  memcpy(rnt + 1, "MODULE", 6);
  write16le(rnt + 7, 0);                   // ordinal 0 (module name)
  rnt[9] = 0;                              // terminator

  // Write entry table (just a terminator byte).
  buf[entryTableOffset] = 0;

  for (auto [i, nameOffset] : llvm::enumerate(neModules))
    write16le(buf + moduleTableOffset + i * 2, nameOffset);
  memcpy(buf + namesTableOffset, neNames.data(), neNames.size());

  // Write section data.
  {
    parallel::TaskGroup tg;
    for (OutputSection *sec : ctx.outputSections)
      if (needsOffset(*sec))
        sec->writeTo<ELFT>(ctx, ctx.bufferStart + sec->offset, tg);
  }
  for (OutputSection *sec : allSegs) {
    auto it = neFixups.find(sec);
    if (it == neFixups.end())
      continue;
    uint64_t segmentOffset = sec == neDataSection ? neDataOffset : sec->offset;
    uint64_t segmentSize = sec == neDataSection ? neDataFileSize : sec->size;
    uint8_t *fix = buf + segmentOffset + segmentSize;
    write16le(fix, it->second.size());
    fix += 2;
    for (const NEFixup &r : it->second) {
      if (!r.addend)
        write16le(buf + segmentOffset + r.source, 0xffff);
      else
        write16le(buf + segmentOffset + r.source,
                  r.type == 2 ? r.addend / 16 : r.addend);
      if (r.type == 3)
        write16le(buf + segmentOffset + r.source + 2, 0);
      fix[0] = r.type;
      fix[1] = r.flags | (r.addend ? 4 : 0);
      write16le(fix + 2, r.source);
      write16le(fix + 4, r.module);
      write16le(fix + 6, r.target);
      fix += 8;
    }
  }
}

void Writer::assignFileOffsetsLE() {
  fileSize = 0;
  if (ctx.hasDynsym) {
    ErrAlways(ctx) << "LE output does not support a dynamic symbol table";
    return;
  }

  for (OutputSection *sec : ctx.outputSections)
    if (sec->size && (sec->flags & SHF_ALLOC) &&
        !llvm::is_contained(FixedLELayout::SectionNames, sec->name))
      ErrAlways(ctx) << "unsupported allocatable LE section " << sec->name;

  uint64_t end = FixedLELayout::TextAddress;
  uint64_t dataSize = 0;
  for (StringRef name : FixedLELayout::SectionNames) {
    OutputSection *sec = findSection(ctx, name);
    if (!sec || !(sec->flags & SHF_ALLOC) || !sec->size)
      continue;

    bool bss = name == ".bss";
    bool executable = name == ".text";
    bool writable = name == ".data" || bss;
    if (sec->type != (bss ? SHT_NOBITS : SHT_PROGBITS) ||
        bool(sec->flags & SHF_EXECINSTR) != executable ||
        bool(sec->flags & SHF_WRITE) != writable || (sec->flags & SHF_TLS)) {
      ErrAlways(ctx) << "incompatible type or flags for LE section " << name;
      continue;
    }
    if (sec->addr < end || sec->addr % FixedLELayout::PageSize ||
        sec->addr > UINT32_MAX ||
        sec->size > uint64_t(UINT32_MAX) + 1 - sec->addr) {
      ErrAlways(ctx) << "LE section " << name
                     << " requires a non-overlapping, page-aligned higher-half "
                        "address";
      continue;
    }
    if (sec->getLMA() != sec->addr - FixedLELayout::VirtualBase) {
      ErrAlways(ctx) << "LE section " << name
                     << " must map to LMA = VMA - 0xc0000000";
      continue;
    }

    le.sections.push_back(sec);
    end = alignTo(sec->addr + sec->size, FixedLELayout::PageSize);
    uint32_t pages = divideCeil(sec->size, FixedLELayout::PageSize);
    le.pageCount += pages;
    if (!bss) {
      sec->offset = dataSize;
      dataSize += uint64_t(pages) * FixedLELayout::PageSize;
      le.dataPageCount += pages;
      le.lastPageSize = (sec->size - 1) % FixedLELayout::PageSize + 1;
    }
  }

  if (errCount(ctx))
    return;
  if (le.sections.empty() || le.sections.front()->name != ".text" ||
      le.sections.front()->addr != FixedLELayout::TextAddress ||
      getEntryAddr(ctx) != FixedLELayout::TextAddress) {
    ErrAlways(ctx) << "LE output requires .text and entry at 0xc0110000";
    return;
  }

  le.pageMapOffset = FixedLELayout::ObjectOffset +
                     le.sections.size() * FixedLELayout::ObjectSize;
  le.fixupOffset = le.pageMapOffset + le.pageCount * 4;
  le.nameOffset = le.fixupOffset + (le.pageCount + 1) * 4;
  le.entryOffset = le.nameOffset + 9;    // VMM32 and name-table terminator.
  le.importOffset = le.entryOffset + 11; // One 32-bit entry and terminator.
  le.dataOffset = alignTo(FixedLELayout::HeaderOffset + le.importOffset + 1,
                          FixedLELayout::PageSize);
  fileSize = le.dataOffset + dataSize - FixedLELayout::PageSize + le.lastPageSize;
  for (OutputSection *sec : le.sections)
    if (sec->type != SHT_NOBITS)
      sec->offset += le.dataOffset;
}

template <class ELFT> void Writer::writeSectionsLE() {
  uint8_t *buf = ctx.bufferStart;
  std::fill_n(buf, fileSize, 0);
  write16le(buf, 0x5a4d);       // MZ
  write16le(buf + 0x04, 1);   // One DOS page.
  write16le(buf + 0x08, 4);   // Four DOS header paragraphs.
  write32le(buf + 0x3c, FixedLELayout::HeaderOffset);

  uint8_t *header = buf + FixedLELayout::HeaderOffset;
  write16le(header, 0x454c);         // LE
  write16le(header + 0x08, 2);       // 386
  write16le(header + 0x0a, 4);       // Windows/386
  write32le(header + 0x0c, 1);       // Module version.
  write32le(header + 0x10, 0x38000); // Protected mode, no fixups.
  write32le(header + 0x14, le.pageCount);
  write32le(header + 0x18, 1); // Entry is the start of the first object.
  write32le(header + 0x28, FixedLELayout::PageSize);
  write32le(header + 0x2c, le.lastPageSize);
  write32le(header + 0x30, le.nameOffset - le.fixupOffset);
  write32le(header + 0x38, le.importOffset + 1 - FixedLELayout::ObjectOffset);
  write32le(header + 0x40, FixedLELayout::ObjectOffset);
  write32le(header + 0x44, le.sections.size());
  write32le(header + 0x48, le.pageMapOffset);
  write32le(header + 0x58, le.nameOffset);
  write32le(header + 0x5c, le.entryOffset);
  write32le(header + 0x68, le.fixupOffset);
  write32le(header + 0x6c, le.nameOffset); // Empty fixup record table.
  write32le(header + 0x70, le.importOffset);
  write32le(header + 0x78, le.importOffset);
  write32le(header + 0x80, le.dataOffset);
  write32le(header + 0x84, le.dataPageCount);

  const uint8_t name[] = {5, 'V', 'M', 'M', '3', '2'};
  llvm::copy(name, header + le.nameOffset);
  const uint8_t entry[] = {1, 3, 1, 0, 1};
  llvm::copy(entry, header + le.entryOffset);

  uint32_t pageMapIndex = 1;
  uint32_t dataPageIndex = 1;
  parallel::TaskGroup tasks;
  for (auto [index, sec] : llvm::enumerate(le.sections)) {
    uint8_t *object = header + FixedLELayout::ObjectOffset +
                      index * FixedLELayout::ObjectSize;
    uint32_t pages = divideCeil(sec->size, FixedLELayout::PageSize);
    uint32_t flags = 0x2041; // 32-bit, preloaded, readable.
    if (sec->flags & SHF_WRITE)
      flags |= 2;
    if (sec->flags & SHF_EXECINSTR)
      flags |= 4;
    write32le(object, sec->size);
    write32le(object + 4, sec->addr);
    write32le(object + 8, flags);
    write32le(object + 12, pageMapIndex);
    write32le(object + 16, pages);

    bool bss = sec->type == SHT_NOBITS;
    for (uint32_t page = 0; page < pages; ++page) {
      uint8_t *map = header + le.pageMapOffset + 4 * (pageMapIndex++ - 1);
      if (bss) {
        map[3] = 3; // Zero-filled page with no file payload.
      } else {
        write16le(map, dataPageIndex >> 8);
        map[2] = dataPageIndex++;
      }
    }
    if (!bss)
      sec->writeTo<ELFT>(ctx, buf + sec->offset, tasks);
  }
}

void Writer::assignFileOffsetsROM() {
  // BIOS option ROM: 55 AA <size> <code...> <checksum>
  // Header is 3 bytes; entry point is at offset 3.
  const uint64_t romHeaderSize = 3;

  auto needsOffset = [](OutputSection &sec) {
    return sec.type != SHT_NOBITS && (sec.flags & SHF_ALLOC) && sec.size > 0;
  };

  uint64_t minAddr = UINT64_MAX;
  for (OutputSection *sec : ctx.outputSections)
    if (needsOffset(*sec)) {
      sec->offset = sec->getLMA();
      minAddr = std::min(minAddr, sec->offset);
    }

  // Place sections after the 3-byte ROM header.
  uint64_t rawSize = romHeaderSize;
  for (OutputSection *sec : ctx.outputSections)
    if (needsOffset(*sec)) {
      sec->offset = (sec->offset - minAddr) + romHeaderSize;
      rawSize = std::max(rawSize, sec->offset + sec->size);
    }

  if (minAddr == UINT64_MAX) {
    ErrAlways(ctx) << "option ROM output has no initialized allocatable sections";
    return;
  }

  // Pad to 512-byte boundary (ROM size must be multiple of 512).
  fileSize = alignTo(rawSize, 512);
  uint64_t blocks = fileSize / 512;
  if (blocks == 0 || blocks > UINT8_MAX) {
    ErrAlways(ctx) << "BIOS option ROM needs " << blocks
                   << " 512-byte blocks; the header limit is 255";
    return;
  }
}

template <class ELFT> void Writer::writeSectionsROM() {
  uint8_t *buf = ctx.bufferStart;

  // Write ROM signature.
  buf[0] = 0x55;
  buf[1] = 0xAA;
  // Size in 512-byte blocks.
  buf[2] = static_cast<uint8_t>(fileSize / 512);

  // Write sections after the 3-byte header. Use a scoped TaskGroup so
  // all parallel writes complete before we compute the checksum.
  {
    parallel::TaskGroup tg;
    for (OutputSection *sec : ctx.outputSections)
      if (sec->flags & SHF_ALLOC)
        sec->writeTo<ELFT>(ctx, ctx.bufferStart + sec->offset, tg);
  }

  // Compute checksum: all bytes in the ROM must sum to 0.
  // Set the last byte to make the total sum zero.
  uint8_t sum = 0;
  for (uint64_t i = 0; i < fileSize - 1; ++i)
    sum += buf[i];
  buf[fileSize - 1] = static_cast<uint8_t>(0 - sum);
}

static void fillTrap(std::array<uint8_t, 4> trapInstr, uint8_t *i,
                     uint8_t *end) {
  for (; i + 4 <= end; i += 4)
    memcpy(i, trapInstr.data(), 4);
}

// Fill executable segments with trap instructions. This includes both the
// gaps between sections (due to alignment) and the tail padding to the page
// boundary. Even though it is not required by any standard, it is in general
// a good thing to do for security reasons.
void Writer::writeTrapInstr() {
  // Fill gaps between consecutive sections in the same executable segment.
  OutputSection *prev = nullptr;
  for (OutputSection *sec : ctx.outputSections) {
    PhdrEntry *p = sec->ptLoad;
    if (!p || !(p->p_flags & PF_X))
      continue;
    if (prev && prev->ptLoad == p)
      fillTrap(ctx.target->trapInstr,
               ctx.bufferStart + alignDown(prev->offset + prev->size, 4),
               ctx.bufferStart + sec->offset);
    prev = sec;
  }

  // Fill the last page.
  for (std::unique_ptr<PhdrEntry> &p : ctx.phdrs)
    if (p->p_type == PT_LOAD && (p->p_flags & PF_X))
      fillTrap(
          ctx.target->trapInstr,
          ctx.bufferStart + alignDown(p->firstSec->offset + p->p_filesz, 4),
          ctx.bufferStart + alignToPowerOf2(p->firstSec->offset + p->p_filesz,
                                            ctx.arg.maxPageSize));

  // Round up the file size of the last segment to the page boundary iff it is
  // an executable segment to ensure that other tools don't accidentally
  // trim the instruction padding (e.g. when stripping the file).
  PhdrEntry *last = nullptr;
  for (std::unique_ptr<PhdrEntry> &p : ctx.phdrs)
    if (p->p_type == PT_LOAD)
      last = p.get();

  if (last && (last->p_flags & PF_X)) {
    last->p_filesz = alignToPowerOf2(last->p_filesz, ctx.arg.maxPageSize);
    // p_memsz might be larger than the aligned p_filesz due to trailing BSS
    // sections. Don't decrease it.
    last->p_memsz = std::max(last->p_memsz, last->p_filesz);
  }
}

// Write section contents to a mmap'ed file.
template <class ELFT> void Writer::writeSections() {
  llvm::TimeTraceScope timeScope("Write sections");

  {
    // In -r or --emit-relocs mode, write the relocation sections first as in
    // ELf_Rel targets we might find out that we need to modify the relocated
    // section while doing it.
    parallel::TaskGroup tg;
    for (OutputSection *sec : ctx.outputSections)
      if (isStaticRelSecType(sec->type))
        sec->writeTo<ELFT>(ctx, ctx.bufferStart + sec->offset, tg);
  }
  {
    parallel::TaskGroup tg;
    for (OutputSection *sec : ctx.outputSections)
      if (!isStaticRelSecType(sec->type))
        sec->writeTo<ELFT>(ctx, ctx.bufferStart + sec->offset, tg);
  }

  // Finally, check that all dynamic relocation addends were written correctly.
  if (ctx.arg.checkDynamicRelocs && ctx.arg.writeAddends) {
    for (OutputSection *sec : ctx.outputSections)
      if (isStaticRelSecType(sec->type))
        sec->checkDynRelAddends(ctx);
  }
}

// Computes a hash value of Data using a given hash function.
// In order to utilize multiple cores, we first split data into 1MB
// chunks, compute a hash for each chunk, and then compute a hash value
// of the hash values.
static void
computeHash(llvm::MutableArrayRef<uint8_t> hashBuf,
            llvm::ArrayRef<uint8_t> data,
            std::function<void(uint8_t *dest, ArrayRef<uint8_t> arr)> hashFn) {
  std::vector<ArrayRef<uint8_t>> chunks = split(data, 1024 * 1024);
  const size_t hashesSize = chunks.size() * hashBuf.size();
  std::unique_ptr<uint8_t[]> hashes(new uint8_t[hashesSize]);

  // Compute hash values.
  parallelFor(0, chunks.size(), [&](size_t i) {
    hashFn(hashes.get() + i * hashBuf.size(), chunks[i]);
  });

  // Write to the final output buffer.
  hashFn(hashBuf.data(), ArrayRef(hashes.get(), hashesSize));
}

void Writer::writeBuildId() {
  if (!ctx.in.buildId || !ctx.in.buildId->getParent())
    return;

  if (ctx.arg.buildId == BuildIdKind::Hexstring) {
    ctx.in.buildId->writeBuildId(ctx.arg.buildIdVector);
    return;
  }

  // Compute a hash of all sections of the output file.
  size_t hashSize = ctx.in.buildId->hashSize;
  std::unique_ptr<uint8_t[]> buildId(new uint8_t[hashSize]);
  MutableArrayRef<uint8_t> output(buildId.get(), hashSize);
  llvm::ArrayRef<uint8_t> input{ctx.bufferStart, size_t(fileSize)};

  // Fedora introduced build ID as "approximation of true uniqueness across all
  // binaries that might be used by overlapping sets of people". It does not
  // need some security goals that some hash algorithms strive to provide, e.g.
  // (second-)preimage and collision resistance. In practice people use 'md5'
  // and 'sha1' just for different lengths. Implement them with the more
  // efficient BLAKE3.
  switch (ctx.arg.buildId) {
  case BuildIdKind::Fast:
    computeHash(output, input, [](uint8_t *dest, ArrayRef<uint8_t> arr) {
      write64le(dest, xxh3_64bits(arr));
    });
    break;
  case BuildIdKind::Md5:
    computeHash(output, input, [&](uint8_t *dest, ArrayRef<uint8_t> arr) {
      memcpy(dest, BLAKE3::hash<16>(arr).data(), hashSize);
    });
    break;
  case BuildIdKind::Sha1:
    computeHash(output, input, [&](uint8_t *dest, ArrayRef<uint8_t> arr) {
      memcpy(dest, BLAKE3::hash<20>(arr).data(), hashSize);
    });
    break;
  case BuildIdKind::Uuid:
    if (auto ec = llvm::getRandomBytes(buildId.get(), hashSize))
      ErrAlways(ctx) << "entropy source failure: " << ec.message();
    break;
  default:
    llvm_unreachable("unknown BuildIdKind");
  }
  ctx.in.buildId->writeBuildId(output);
}
