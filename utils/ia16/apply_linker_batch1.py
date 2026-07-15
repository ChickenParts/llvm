#!/usr/bin/env python3
"""Apply IA-16 linker-format hardening batch 1.

The script is assertion-heavy by design.  GitHub Actions applies it to a clean
checkout, builds LLD/MC, runs focused tests, and only then commits the source
changes to the workstream branch.
"""

from __future__ import annotations

from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[2]


def read(rel: str) -> str:
    return (ROOT / rel).read_text()


def write(rel: str, text: str) -> None:
    path = ROOT / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text)


def replace_once(rel: str, old: str, new: str) -> None:
    text = read(rel)
    count = text.count(old)
    if count != 1:
        raise RuntimeError(f"{rel}: expected one exact match, found {count}")
    write(rel, text.replace(old, new, 1))


def regex_once(rel: str, pattern: str, replacement: str) -> None:
    text = read(rel)
    updated, count = re.subn(pattern, replacement, text, count=1, flags=re.S)
    if count != 1:
        raise RuntimeError(f"{rel}: expected one regex match, found {count}")
    write(rel, updated)


# ---------------------------------------------------------------------------
# OMFWriter owns segment bytes and can represent uninitialized segment length.
# ---------------------------------------------------------------------------
replace_once(
    "llvm/include/llvm/MC/OMFWriter.h",
    """  unsigned addSegment(StringRef name, StringRef className,
                       ArrayRef<uint8_t> data,
                       uint8_t alignment = SEGATTR_PARA,
                       uint8_t combination = SEGCOMB_PUBLIC);
""",
    """  unsigned addSegment(StringRef name, StringRef className,
                       ArrayRef<uint8_t> data,
                       uint8_t alignment = SEGATTR_PARA,
                       uint8_t combination = SEGCOMB_PUBLIC);

  /// Add an uninitialized segment. SEGDEF records its logical length, but no
  /// LEDATA records are emitted. This is the OMF representation of BSS.
  unsigned addUninitializedSegment(
      StringRef name, StringRef className, uint32_t length,
      uint8_t alignment = SEGATTR_PARA,
      uint8_t combination = SEGCOMB_PUBLIC);
""",
)

replace_once(
    "llvm/include/llvm/MC/OMFWriter.h",
    """    ArrayRef<uint8_t> data;
    uint8_t alignment;
""",
    """    SmallVector<uint8_t, 0> data;
    uint32_t length;
    uint8_t alignment;
""",
)

replace_once(
    "llvm/lib/MC/OMFWriter.cpp",
    """  seg.data = data;
  seg.alignment = alignment;
""",
    """  seg.data.assign(data.begin(), data.end());
  seg.length = data.size();
  seg.alignment = alignment;
""",
)

replace_once(
    "llvm/lib/MC/OMFWriter.cpp",
    """  return segments.size(); // 1-based
}

//===----------------------------------------------------------------------===//
// Public API: addGroup
""",
    """  return segments.size(); // 1-based
}

unsigned OMFWriter::addUninitializedSegment(StringRef name,
                                             StringRef className,
                                             uint32_t length,
                                             uint8_t alignment,
                                             uint8_t combination) {
  SegmentInfo seg;
  seg.nameIndex = getOrAddName(name);
  seg.classIndex = getOrAddName(className);
  seg.overlayIndex = 0;
  seg.length = length;
  seg.alignment = alignment;
  seg.combination = combination;
  seg.use32 = false;
  segments.push_back(std::move(seg));
  return segments.size();
}

//===----------------------------------------------------------------------===//
// Public API: addGroup
""",
)

replace_once(
    "llvm/lib/MC/OMFWriter.cpp",
    """    bool big = (seg.data.size() == 0x10000);
""",
    """    bool big = (seg.length == 0x10000);
""",
)
replace_once(
    "llvm/lib/MC/OMFWriter.cpp",
    """    uint16_t segLen = big ? 0 : static_cast<uint16_t>(seg.data.size());
""",
    """    uint16_t segLen = big ? 0 : static_cast<uint16_t>(seg.length);
""",
)

replace_once(
    "llvm/lib/MC/OMFWriter.cpp",
    """Error OMFWriter::write(raw_ostream &OS) {
  // Validate basic constraints.
  for (const auto &seg : segments) {
    if (seg.data.size() > 0x10000)
      return make_error<StringError>(
          "OMF segment too large (max 64KB for 16-bit)",
          inconvertibleErrorCode());
  }

""",
    """Error OMFWriter::write(raw_ostream &OS) {
  auto stringTooLong = [](StringRef S) { return S.size() > UINT8_MAX; };
  if (stringTooLong(moduleName))
    return make_error<StringError>("OMF module name exceeds 255 bytes",
                                   inconvertibleErrorCode());
  for (StringRef Name : lnames)
    if (stringTooLong(Name))
      return make_error<StringError>("OMF logical name exceeds 255 bytes",
                                     inconvertibleErrorCode());
  for (const auto &Sym : pubSymbols)
    if (stringTooLong(Sym.name))
      return make_error<StringError>("OMF public symbol exceeds 255 bytes",
                                     inconvertibleErrorCode());
  for (const auto &Sym : extSymbols)
    if (stringTooLong(Sym.name))
      return make_error<StringError>("OMF external symbol exceeds 255 bytes",
                                     inconvertibleErrorCode());

  for (const auto &seg : segments) {
    if (seg.length > 0x10000)
      return make_error<StringError>(
          "OMF segment too large (max 64KB for 16-bit)",
          inconvertibleErrorCode());
    if (seg.data.size() > seg.length)
      return make_error<StringError>(
          "OMF initialized data exceeds segment length",
          inconvertibleErrorCode());
  }

""",
)

# MC-level writer: preserve BSS as an uninitialized SEGDEF and reject narrowing.
replace_once(
    "llvm/lib/MC/OMFObjectWriter.cpp",
    """    SectionBuffers.emplace_back();
    auto &Buf = SectionBuffers.back();
    if (!Sec.isBssSection()) {
      raw_svector_ostream VecOS(Buf);
      Asm->writeSectionData(VecOS, &Sec);
    } else {
      Buf.resize(Size, 0);
    }

    StringRef Name = Sec.getName();
    ArrayRef<uint8_t> Data(reinterpret_cast<const uint8_t *>(Buf.data()),
                           Buf.size());
    unsigned Idx = W.addSegment(Name, classForSection(Sec), Data,
                                alignToSegAttr(Sec.getAlign()),
                                omf::SEGCOMB_PUBLIC);
""",
    """    if (Size > 0x10000) {
      Asm->getContext().reportError({},
          "OMF segment exceeds the 64KB 16-bit segment limit");
      continue;
    }

    StringRef Name = Sec.getName();
    unsigned Idx;
    if (Sec.isBssSection()) {
      Idx = W.addUninitializedSegment(Name, classForSection(Sec), Size,
                                      alignToSegAttr(Sec.getAlign()),
                                      omf::SEGCOMB_PUBLIC);
    } else {
      SectionBuffers.emplace_back();
      auto &Buf = SectionBuffers.back();
      raw_svector_ostream VecOS(Buf);
      Asm->writeSectionData(VecOS, &Sec);
      ArrayRef<uint8_t> Data(reinterpret_cast<const uint8_t *>(Buf.data()),
                             Buf.size());
      Idx = W.addSegment(Name, classForSection(Sec), Data,
                         alignToSegAttr(Sec.getAlign()),
                         omf::SEGCOMB_PUBLIC);
    }
""",
)

replace_once(
    "llvm/lib/MC/OMFObjectWriter.cpp",
    """    uint64_t Off = Asm->getSymbolOffset(Sym);
    W.addPublicSymbol(Sym.getName(), It->second, static_cast<uint16_t>(Off));
""",
    """    uint64_t Off = Asm->getSymbolOffset(Sym);
    if (Off > UINT16_MAX) {
      Asm->getContext().reportError({},
          "OMF public symbol offset exceeds 16 bits");
      continue;
    }
    W.addPublicSymbol(Sym.getName(), It->second, static_cast<uint16_t>(Off));
""",
)

replace_once(
    "llvm/lib/MC/OMFObjectWriter.cpp",
    """    uint32_t DataOff = static_cast<uint32_t>(FragOff + PF.FragmentOffset);

    omf::WriterFixup WF;
""",
    """    uint64_t DataOff = FragOff + PF.FragmentOffset;
    if (DataOff > UINT16_MAX) {
      Asm->getContext().reportError({},
          "OMF fixup offset exceeds 16 bits");
      continue;
    }
    if (!isInt<16>(PF.Addend)) {
      Asm->getContext().reportError({},
          "OMF fixup displacement exceeds 16 bits");
      continue;
    }

    omf::WriterFixup WF;
""",
)


# ---------------------------------------------------------------------------
# MZ: canonical segment:offset locations and header-field validation.
# ---------------------------------------------------------------------------
replace_once(
    "lld/ELF/Writer.cpp",
    """struct MZHeader {
""",
    """static bool encodeMZAddress(Ctx &ctx, uint64_t linear, StringRef what,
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
""",
)

replace_once(
    "lld/ELF/Writer.cpp",
    """  uint64_t relocTableSize = numSegRelocs * 4;
  mzHeaderSize = alignTo(28 + relocTableSize, 16);

  // Compute minimum LMA so sections are laid out relative to it.
""",
    """  if (numSegRelocs > UINT16_MAX) {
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

  // Compute minimum LMA so sections are laid out relative to it.
""",
)

replace_once(
    "lld/ELF/Writer.cpp",
    """  // Place sections after the MZ header.
  fileSize = mzHeaderSize;
""",
    """  if (minAddr == UINT64_MAX) {
    ErrAlways(ctx) << "MZ output has no initialized allocatable sections";
    return;
  }

  // Place sections after the MZ header.
  fileSize = mzHeaderSize;
""",
)

replace_once(
    "lld/ELF/Writer.cpp",
    """          uint16_t relocOfs = static_cast<uint16_t>(imageOff & 0xFFFF);
          uint16_t relocSeg = 0;
          mzRelocations.push_back({relocOfs, relocSeg});
""",
    """          if (fileOff + 2 > fileSize) {
            ErrAlways(ctx) << "MZ relocation site lies outside the load image";
            return;
          }
          uint16_t relocSeg, relocOfs;
          if (!encodeMZAddress(ctx, imageOff, "MZ relocation", relocSeg,
                               relocOfs))
            return;
          mzRelocations.push_back({relocOfs, relocSeg});
""",
)

replace_once(
    "lld/ELF/Writer.cpp",
    """  hdr.headerSize = mzHeaderSize / 16; // in paragraphs
  hdr.relocTableOfs = 28; // relocation table right after fixed header
  hdr.numRelocations = static_cast<uint16_t>(mzRelocations.size());

  // File size in 512-byte pages.
  hdr.numPages = (fileSize + 511) / 512;
  hdr.lastPageSize = fileSize % 512;

  // Entry point: CS:IP relative to load segment. For tiny model, CS=0 and
  // IP is the entry address relative to the image base.
  uint64_t entryAddr = getEntryAddr(ctx);
  hdr.initIP = static_cast<uint16_t>(entryAddr - baseAddr);
  hdr.initCS = 0;

  // Stack at end of 64KB segment (tiny model: SS=CS=0).
  hdr.initSS = 0;
  hdr.initSP = 0xFFFE;

  // Extra memory allocation.
  hdr.minAlloc = 0;
  hdr.maxAlloc = 0xFFFF;
""",
    """  hdr.headerSize = static_cast<uint16_t>(mzHeaderSize / 16);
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

  uint64_t entryAddr = getEntryAddr(ctx);
  if (entryAddr < baseAddr) {
    ErrAlways(ctx) << "MZ entry point precedes the load image";
    return;
  }
  if (!encodeMZAddress(ctx, entryAddr - baseAddr, "MZ entry point", hdr.initCS,
                       hdr.initIP))
    return;

  // Include NOBITS in the in-memory image and place a full 64KB stack after it.
  uint64_t memoryEnd = 0;
  for (OutputSection *sec : ctx.outputSections) {
    if (!(sec->flags & SHF_ALLOC) || sec->size == 0)
      continue;
    if (sec->addr < baseAddr) {
      ErrAlways(ctx) << "MZ section " << sec->name
                     << " precedes the load image base";
      return;
    }
    memoryEnd = std::max(memoryEnd, sec->addr - baseAddr + sec->size);
  }
  uint64_t stackBase = alignTo(memoryEnd, 16);
  uint16_t unusedStackOffset;
  if (!encodeMZAddress(ctx, stackBase, "MZ stack", hdr.initSS,
                       unusedStackOffset) || unusedStackOffset != 0) {
    if (!errCount(ctx))
      ErrAlways(ctx) << "MZ stack base is not paragraph aligned";
    return;
  }
  hdr.initSP = 0xfffe;

  uint64_t initializedBytes = fileSize - mzHeaderSize;
  uint64_t requiredBytes = stackBase + 0x10000;
  uint64_t extraBytes = requiredBytes > initializedBytes
                            ? requiredBytes - initializedBytes
                            : 0;
  uint64_t minAlloc = divideCeil(extraBytes, uint64_t(16));
  if (minAlloc > UINT16_MAX) {
    ErrAlways(ctx) << "MZ image and default stack require " << minAlloc
                   << " extra paragraphs; the format limit is 65535";
    return;
  }
  hdr.minAlloc = static_cast<uint16_t>(minAlloc);
  hdr.maxAlloc = 0xffff;
""",
)


# ---------------------------------------------------------------------------
# ELKS and option ROM output must diagnose field overflow, never wrap.
# ---------------------------------------------------------------------------
replace_once(
    "lld/ELF/Writer.cpp",
    """  // Write the ELKS a.out header (32 bytes, little-endian).
""",
    """  if (textSize > UINT16_MAX || dataSize > UINT16_MAX ||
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
""",
)
replace_once(
    "lld/ELF/Writer.cpp",
    """  write16le(buf + 16, static_cast<uint16_t>(textSize + dataSize + bssSize)); // chmem
""",
    """  write16le(buf + 16, static_cast<uint16_t>(totalMemory)); // chmem
""",
)

replace_once(
    "lld/ELF/Writer.cpp",
    """  // Pad to 512-byte boundary (ROM size must be multiple of 512).
  fileSize = alignTo(rawSize, 512);
}
""",
    """  if (minAddr == UINT64_MAX) {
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
""",
)


# ---------------------------------------------------------------------------
# LLD OMF output: no pointer-before-object trick, no leaks, preserve BSS length,
# and reject every narrowing/unsupported relocation explicitly.
# ---------------------------------------------------------------------------
replace_once(
    "lld/ELF/Writer.cpp",
    """    unsigned segIdx;
    if (osec->type == SHT_NOBITS) {
      // BSS: no data, just the length via SEGDEF.
      segIdx = omf.addSegment(osec->name, className,
                              ArrayRef<uint8_t>(), alignment, SEGCOMB_PUBLIC);
    } else {
      // Allocate a buffer and write section contents into it.
      auto *sectionBuf = new uint8_t[osec->size];
      memset(sectionBuf, 0, osec->size);
      {
        parallel::TaskGroup tg;
        osec->writeTo<ELFT>(ctx, sectionBuf - osec->offset, tg);
      }
      segIdx = omf.addSegment(osec->name, className,
                               ArrayRef<uint8_t>(sectionBuf, osec->size),
                               alignment, SEGCOMB_PUBLIC);
    }
""",
    """    if (osec->size > 0x10000) {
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
""",
)

replace_once(
    "lld/ELF/Writer.cpp",
    """    uint16_t offset = static_cast<uint16_t>(d->getVA(ctx) - osec->addr);
    omf.addPublicSymbol(d->getName(), segIdx, offset, grpIdx);
""",
    """    uint64_t symbolOffset = d->getVA(ctx) - osec->addr;
    if (symbolOffset > UINT16_MAX) {
      ErrAlways(ctx) << "OMF public symbol " << d->getName()
                     << " has an offset that exceeds 16 bits";
      return;
    }
    omf.addPublicSymbol(d->getName(), segIdx,
                        static_cast<uint16_t>(symbolOffset), grpIdx);
""",
)

replace_once(
    "lld/ELF/Writer.cpp",
    """          WriterFixup fix = {};
          fix.segIndex = segIdx;
          fix.dataOffset =
              static_cast<uint16_t>(isec->outSecOff + rel.offset);
""",
    """          uint64_t dataOffset = isec->outSecOff + rel.offset;
          if (dataOffset > UINT16_MAX) {
            ErrAlways(ctx) << "OMF fixup offset in section " << osec->name
                           << " exceeds 16 bits";
            return;
          }
          WriterFixup fix = {};
          fix.segIndex = segIdx;
          fix.dataOffset = static_cast<uint16_t>(dataOffset);
""",
)

replace_once(
    "lld/ELF/Writer.cpp",
    """          } else {
            // Unknown relocation type -- skip.
            continue;
          }

          omf.addFixup(fix);
""",
    """          } else {
            ErrAlways(ctx) << "cannot represent relocation " << rel.type
                           << " in 16-bit OMF output";
            return;
          }

          omf.addFixup(fix);
""",
)

replace_once(
    "lld/ELF/Writer.cpp",
    """        uint16_t offset =
            static_cast<uint16_t>(startSym->getVA(ctx) - osec->addr);
        omf.setEntryPoint(it->second, offset);
""",
    """        uint64_t entryOffset = startSym->getVA(ctx) - osec->addr;
        if (entryOffset > UINT16_MAX) {
          ErrAlways(ctx) << "OMF entry point offset exceeds 16 bits";
          return;
        }
        omf.setEntryPoint(it->second,
                          static_cast<uint16_t>(entryOffset));
""",
)


# ---------------------------------------------------------------------------
# Tests.
# ---------------------------------------------------------------------------
replace_once(
    "lld/test/ELF/ia16-omf.s",
    """# RUN: od -A x -t x1 -N 1 %t.obj | FileCheck --check-prefix=THEADR %s
""",
    """# RUN: od -A x -t x1 -N 1 %t.obj | FileCheck --check-prefix=THEADR %s
# RUN: llvm-objdump --private-headers %t.obj | FileCheck --check-prefix=HDR %s
""",
)
replace_once(
    "lld/test/ELF/ia16-omf.s",
    """# MODEND: 8a

.section .text,"ax",@progbits
""",
    """# MODEND: 8a

## NOBITS must be represented by SEGDEF length without LEDATA zero fill.
# HDR: .bss class=BSS length=0x20

.section .text,"ax",@progbits
""",
)
replace_once(
    "lld/test/ELF/ia16-omf.s",
    """_start:
  ret
""",
    """_start:
  ret

.section .bss,"aw",@nobits
.space 32
""",
)

write(
    "lld/test/ELF/ia16-format-limits.test",
    r"""# REQUIRES: x86
# RUN: split-file %s %t
# RUN: yaml2obj %t/mz.yaml -o %t/mz.o
# RUN: ld.lld -m elf_ia16 --oformat mz -T %t/mz.ld -e _start %t/mz.o -o %t/mz.exe
# RUN: od -An -v -t x1 -j 28 -N 4 %t/mz.exe | FileCheck --check-prefix=MZ-RELOC %s
# RUN: od -An -v -t x2 -j 20 -N 4 %t/mz.exe | FileCheck --check-prefix=MZ-ENTRY %s
# MZ-RELOC: 00 00 02 10
# MZ-ENTRY: 0000 0000

# RUN: llvm-mc -filetype=obj -triple=ia16-none-elf %t/large-rom.s -o %t/large-rom.o
# RUN: not ld.lld -m elf_ia16 --oformat rom %t/large-rom.o -o /dev/null 2>&1 | FileCheck --check-prefix=ROM-LIMIT %s
# ROM-LIMIT: BIOS option ROM needs 256 512-byte blocks; the header limit is 255

# RUN: llvm-mc -filetype=obj -triple=ia16-none-elf %t/large-elks.s -o %t/large-elks.o
# RUN: not ld.lld -m elf_ia16 --oformat elks %t/large-elks.o -o /dev/null 2>&1 | FileCheck --check-prefix=ELKS-LIMIT %s
# ELKS-LIMIT: ELKS text/data/bss segment exceeds the 64KB format limit

# RUN: llvm-mc -filetype=obj -triple=ia16-none-elf %t/large-omf.s -o %t/large-omf.o
# RUN: not ld.lld -m elf_ia16 --oformat omf %t/large-omf.o -o /dev/null 2>&1 | FileCheck --check-prefix=OMF-LIMIT %s
# OMF-LIMIT: OMF section .data exceeds the 64KB 16-bit segment limit

#--- mz.yaml
--- !ELF
FileHeader:
  Class:   ELFCLASS32
  Data:    ELFDATA2LSB
  Type:    ET_REL
  Machine: EM_IA16
Sections:
  - Name:  .text
    Type:  SHT_PROGBITS
    Flags: [ SHF_ALLOC, SHF_EXECINSTR ]
    Content: C3
  - Name:  .data
    Type:  SHT_PROGBITS
    Flags: [ SHF_ALLOC, SHF_WRITE ]
    Content: '0000'
  - Name:  .rel.data
    Type:  SHT_REL
    Info:  .data
    Relocations:
      - Offset: 0
        Symbol: target
        Type:   R_IA16_SEG16
Symbols:
  - Name:    _start
    Type:    STT_FUNC
    Section: .text
  - Name:    target
    Type:    STT_OBJECT
    Section: .data

#--- mz.ld
SECTIONS {
  . = 0;
  .text : { *(.text) }
  . = 0x10020;
  .data : { *(.data) }
}

#--- large-rom.s
.section .text,"ax",@progbits
.globl _start
_start:
  .space 130558

#--- large-elks.s
.section .text,"ax",@progbits
.globl _start
_start:
  .space 65536

#--- large-omf.s
.section .data,"aw",@progbits
.globl object
object:
  .space 65537
""",
)

print("IA-16 linker batch 1 transformations applied successfully")
