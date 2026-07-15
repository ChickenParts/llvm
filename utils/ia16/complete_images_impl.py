#!/usr/bin/env python3
'''Complete IA-16 flat executable formats: COM, boot/MBR, and option ROM.'''
from __future__ import annotations
import re
from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]

def load(p): return (ROOT/p).read_text(encoding='utf-8')
def save(p,s):
    q=ROOT/p; q.parent.mkdir(parents=True,exist_ok=True); q.write_text(s,encoding='utf-8')
def replace_once(p,old,new):
    s=load(p)
    if new in s: return
    n=s.count(old)
    if n!=1: raise RuntimeError(f'{p}: expected one match, found {n}')
    save(p,s.replace(old,new,1))
def regex_once(p,pat,repl,flags=0):
    s=load(p); t,n=re.subn(pat,repl,s,count=1,flags=flags)
    if n!=1:
        if repl.strip() in s: return
        raise RuntimeError(f'{p}: regex matched {n}')
    save(p,t)

replace_once('lld/ELF/Config.h',
'''  bool oFormatBinary;
  bool oFormatELKS;
''',
'''  bool oFormatBinary;
  bool oFormatCOM;
  bool oFormatMBR;
  bool oFormatELKS;
''')

replace_once('lld/ELF/Driver.cpp',
'''  if (s == "mz" || s == "elks" || s == "rom" || s == "omf" || s == "ne")
    return false; // handled separately
''',
'''  if (s == "com" || s == "mbr" || s == "boot" || s == "mz" ||
      s == "elks" || s == "rom" || s == "omf" || s == "ne")
    return false; // handled separately
''')

replace_once('lld/ELF/Driver.cpp',
'''static bool isOutputFormatMZ(Ctx &ctx, opt::InputArgList &args) {
''',
'''static bool isOutputFormatCOM(Ctx &ctx, opt::InputArgList &args) {
  return args.getLastArgValue(OPT_oformat, "elf") == "com";
}

static bool isOutputFormatMBR(Ctx &ctx, opt::InputArgList &args) {
  StringRef value = args.getLastArgValue(OPT_oformat, "elf");
  return value == "mbr" || value == "boot";
}

static bool isOutputFormatMZ(Ctx &ctx, opt::InputArgList &args) {
''')

replace_once('lld/ELF/Driver.cpp',
'''  ctx.arg.oFormatBinary = isOutputFormatBinary(ctx, args);
  ctx.arg.oFormatELKS = isOutputFormatELKS(ctx, args);
''',
'''  ctx.arg.oFormatBinary = isOutputFormatBinary(ctx, args);
  ctx.arg.oFormatCOM = isOutputFormatCOM(ctx, args);
  ctx.arg.oFormatMBR = isOutputFormatMBR(ctx, args);
  ctx.arg.oFormatELKS = isOutputFormatELKS(ctx, args);
''')

replace_once('lld/ELF/DriverUtils.cpp',
'''  outs << ctx.arg.progName << ": supported targets: elf mz ne elks rom omf\\n";
''',
'''  outs << ctx.arg.progName
       << ": supported targets: elf binary com mbr mz ne elks rom omf\\n";
''')

# Give each firmware/flat format the runtime address that corresponds to the
# bytes reserved by its mandatory entry header.
replace_once('lld/ELF/Arch/IA16.cpp',
'''  defaultImageBase = 0;
''',
'''  // Raw formats reserve an entry trampoline in front of user sections.
  // Their image base is therefore the runtime address of the first section,
  // not the address at which the loader transfers control.
  if (ctx.arg.oFormatCOM)
    defaultImageBase = 0x103; // DOS enters at PSP:0100, E9 trampoline is 3 bytes.
  else if (ctx.arg.oFormatMBR)
    defaultImageBase = 0x7c03; // BIOS enters at physical 0000:7c00.
  else if (ctx.arg.oFormatROM)
    defaultImageBase = 6; // 55 AA size, then E9 rel16 at byte 3.
  else
    defaultImageBase = 0;
''')

replace_once('lld/ELF/Writer.cpp',
'''  void assignFileOffsetsBinary();
  void assignFileOffsetsELKS();
''',
'''  void assignFileOffsetsBinary();
  void assignFileOffsetsCOM();
  void assignFileOffsetsMBR();
  void assignFileOffsetsELKS();
''')
replace_once('lld/ELF/Writer.cpp',
'''  void writeSectionsBinary();
  void writeSectionsELKS();
''',
'''  void writeSectionsBinary();
  void writeSectionsCOM();
  void writeSectionsMBR();
  void writeSectionsELKS();
''')

replace_once('lld/ELF/Writer.cpp',
'''  if (ctx.arg.oFormatOMF)
    assignFileOffsetsOMF();
  else if (ctx.arg.oFormatMZ)
''',
'''  if (ctx.arg.oFormatOMF)
    assignFileOffsetsOMF();
  else if (ctx.arg.oFormatCOM)
    assignFileOffsetsCOM();
  else if (ctx.arg.oFormatMBR)
    assignFileOffsetsMBR();
  else if (ctx.arg.oFormatMZ)
''')

replace_once('lld/ELF/Writer.cpp',
'''    if (ctx.arg.oFormatOMF) {
      writeSectionsOMF();
    } else if (ctx.arg.oFormatMZ) {
''',
'''    if (ctx.arg.oFormatOMF) {
      writeSectionsOMF();
    } else if (ctx.arg.oFormatCOM) {
      writeSectionsCOM();
    } else if (ctx.arg.oFormatMBR) {
      writeSectionsMBR();
    } else if (ctx.arg.oFormatMZ) {
''')

replace_once('lld/ELF/Writer.cpp',
'''        ((!ctx.arg.oFormatBinary && !ctx.arg.oFormatMZ && !ctx.arg.oFormatELKS && !ctx.arg.oFormatOMF && !ctx.arg.oFormatROM && !ctx.arg.oFormatNE) || (sec->flags & SHF_ALLOC)))
''',
'''        ((!ctx.arg.oFormatBinary && !ctx.arg.oFormatCOM &&
          !ctx.arg.oFormatMBR && !ctx.arg.oFormatMZ &&
          !ctx.arg.oFormatELKS && !ctx.arg.oFormatOMF &&
          !ctx.arg.oFormatROM && !ctx.arg.oFormatNE) ||
         (sec->flags & SHF_ALLOC)))
''')

image_impl = r'''
static bool needsLegacyImageBytes(const OutputSection &sec) {
  return sec.type != SHT_NOBITS && (sec.flags & SHF_ALLOC) && sec.size != 0;
}

static bool checkNoRuntimeSegmentFixups(Ctx &ctx, StringRef format) {
  bool valid = true;
  for (InputSectionBase *base : ctx.inputSections) {
    auto *section = dyn_cast<InputSection>(base);
    if (!section || !(section->flags & SHF_ALLOC))
      continue;
    for (const Relocation &rel : section->relocs())
      if (rel.type == R_IA16_SEG16 || rel.type == R_IA16_FAR32) {
        Err(ctx) << format << " cannot carry a loader segment relocation in "
                 << section->name << "+0x" << utohexstr(rel.offset);
        valid = false;
      }
  }
  return valid;
}

template <class ELFT> void Writer<ELFT>::assignFileOffsetsCOM() {
  // DOS loads byte zero of a COM file at PSP:0100.  The linker reserves an E9
  // trampoline at 0100 and lays the first user section at 0103.
  constexpr uint64_t loadAddress = 0x100;
  constexpr uint64_t firstSectionAddress = 0x103;
  fileSize = 3;
  uint64_t memoryEnd = firstSectionAddress;
  for (OutputSection *sec : ctx.outputSections) {
    if (!(sec->flags & SHF_ALLOC))
      continue;
    memoryEnd = std::max(memoryEnd, sec->addr + sec->size);
    if (!needsLegacyImageBytes(*sec))
      continue;
    uint64_t lma = sec->getLMA();
    if (lma < firstSectionAddress) {
      Err(ctx) << "COM section " << sec->name
               << " overlaps the PSP:0100 entry trampoline";
      continue;
    }
    sec->offset = lma - loadAddress;
    fileSize = std::max(fileSize, sec->offset + sec->size);
  }
  if (fileSize > 0xff00 || memoryEnd > 0x10000)
    Err(ctx) << "COM image exceeds the 64 KiB PSP segment";
  checkNoRuntimeSegmentFixups(ctx, "COM");
}

template <class ELFT> void Writer<ELFT>::writeSectionsCOM() {
  uint64_t entry = getEntryAddr(ctx);
  if (entry < 0x103 || entry > 0xffff) {
    Err(ctx) << "COM entry point must be in [0x0103, 0xffff]";
    return;
  }
  uint8_t *buf = ctx.bufferStart;
  buf[0] = 0xe9; // jmp rel16 from PSP:0100
  write16le(buf + 1, static_cast<uint16_t>(entry - 0x103));
  parallel::TaskGroup group;
  for (OutputSection *sec : ctx.outputSections)
    if (sec->flags & SHF_ALLOC)
      sec->writeTo<ELFT>(ctx, buf + sec->offset, group);
}

template <class ELFT> void Writer<ELFT>::assignFileOffsetsMBR() {
  // A legacy BIOS loads the sector at physical 0x7c00 and starts executing
  // there. Reserve an E9 trampoline and the mandatory 55 AA signature.
  constexpr uint64_t loadAddress = 0x7c00;
  constexpr uint64_t firstSectionAddress = 0x7c03;
  fileSize = 512;
  for (OutputSection *sec : ctx.outputSections) {
    if (!needsLegacyImageBytes(*sec))
      continue;
    uint64_t lma = sec->getLMA();
    if (lma < firstSectionAddress) {
      Err(ctx) << "boot-sector section " << sec->name
               << " overlaps the entry trampoline";
      continue;
    }
    sec->offset = lma - loadAddress;
    if (sec->offset + sec->size > 510)
      Err(ctx) << "boot-sector section " << sec->name
               << " overlaps the 0x55aa signature";
  }
}

template <class ELFT> void Writer<ELFT>::writeSectionsMBR() {
  uint64_t entry = getEntryAddr(ctx);
  if (entry < 0x7c03 || entry > 0xffff) {
    Err(ctx) << "boot-sector entry point must be in [0x7c03, 0xffff]";
    return;
  }
  uint8_t *buf = ctx.bufferStart;
  buf[0] = 0xe9;
  write16le(buf + 1, static_cast<uint16_t>(entry - 0x7c03));
  buf[510] = 0x55;
  buf[511] = 0xaa;
  parallel::TaskGroup group;
  for (OutputSection *sec : ctx.outputSections)
    if (sec->flags & SHF_ALLOC)
      sec->writeTo<ELFT>(ctx, buf + sec->offset, group);
}

'''
replace_once('lld/ELF/Writer.cpp',
'// MZ EXE header structure (28 bytes).\n', image_impl + '// MZ EXE header structure (28 bytes).\n')

# Replace ROM layout/writer after the first completion tranche has hardened the
# original implementation. This version reserves an actual entry trampoline.
rom_impl = r'''template <class ELFT> void Writer<ELFT>::assignFileOffsetsROM() {
  constexpr uint64_t romHeaderSize = 6; // signature, size, E9 rel16
  fileSize = romHeaderSize;
  for (OutputSection *sec : ctx.outputSections) {
    if (!needsLegacyImageBytes(*sec))
      continue;
    uint64_t lma = sec->getLMA();
    if (lma < romHeaderSize) {
      Err(ctx) << "option-ROM section " << sec->name
               << " overlaps the six-byte entry header";
      continue;
    }
    sec->offset = lma;
    fileSize = std::max(fileSize, sec->offset + sec->size);
  }
  fileSize = alignTo(fileSize, uint64_t(512));
  if (fileSize / 512 > UINT8_MAX)
    Err(ctx) << "BIOS option ROM exceeds the one-byte block count";
  checkNoRuntimeSegmentFixups(ctx, "BIOS option ROM");
}

template <class ELFT> void Writer<ELFT>::writeSectionsROM() {
  uint8_t *buf = ctx.bufferStart;
  uint64_t entry = getEntryAddr(ctx);
  if (entry < 6 || entry > UINT16_MAX) {
    Err(ctx) << "BIOS option-ROM entry point must be in the first 64 KiB";
    return;
  }
  buf[0] = 0x55;
  buf[1] = 0xaa;
  buf[2] = static_cast<uint8_t>(fileSize / 512);
  buf[3] = 0xe9;
  write16le(buf + 4, static_cast<uint16_t>(entry - 6));
  {
    parallel::TaskGroup group;
    for (OutputSection *sec : ctx.outputSections)
      if (sec->flags & SHF_ALLOC)
        sec->writeTo<ELFT>(ctx, buf + sec->offset, group);
  }
  uint8_t sum = 0;
  for (uint64_t i = 0; i + 1 < fileSize; ++i)
    sum += buf[i];
  buf[fileSize - 1] = static_cast<uint8_t>(0 - sum);
}

'''
regex_once('lld/ELF/Writer.cpp',
r'template <class ELFT> void Writer<ELFT>::assignFileOffsetsROM\(\) \{.*?\n\}\n\ntemplate <class ELFT> void Writer<ELFT>::writeSectionsROM\(\) \{.*?\n\}\n\nstatic void fillTrap',
rom_impl + 'static void fillTrap', flags=re.S)

save('lld/test/ELF/ia16-com.s', r'''# REQUIRES: x86
# RUN: llvm-mc -filetype=obj -triple=ia16-unknown-elf %s -o %t.o
# RUN: ld.lld -m elf_ia16 --oformat=com -e entry %t.o -o %t.com
# RUN: %python -c "b=open(r'%t.com','rb').read(); print(len(b), b[:5].hex())" | FileCheck %s

# CHECK: 5 e9000090c3

.section .text,"ax",@progbits
.globl entry
entry:
  nop
  retw
''')

save('lld/test/ELF/ia16-mbr.s', r'''# REQUIRES: x86
# RUN: llvm-mc -filetype=obj -triple=ia16-unknown-elf %s -o %t.o
# RUN: ld.lld -m elf_ia16 --oformat=mbr -e entry %t.o -o %t.mbr
# RUN: %python -c "b=open(r'%t.mbr','rb').read(); print(len(b), b[:5].hex(), b[-2:].hex())" | FileCheck %s

# CHECK: 512 e90000ebfe 55aa

.section .text,"ax",@progbits
.globl entry
entry:
  jmp entry
''')

save('lld/test/ELF/ia16-rom.s', r'''# REQUIRES: x86
# RUN: llvm-mc -filetype=obj -triple=ia16-unknown-elf %s -o %t.o
# RUN: ld.lld -m elf_ia16 --oformat=rom -e entry %t.o -o %t.rom
# RUN: %python -c "b=open(r'%t.rom','rb').read(); print(len(b), b[:8].hex(), sum(b)&255)" | FileCheck %s

# CHECK: 512 55aa01e90000cb00 0

.section .text,"ax",@progbits
.globl entry
entry:
  lret
''')

print('IA-16 executable image tranche applied')
