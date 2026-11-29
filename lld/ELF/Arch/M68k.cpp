//===- M68k.cpp -----------------------------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "RelocScan.h"
#include "Symbols.h"
#include "SyntheticSections.h"
#include "Target.h"
#include "lld/Common/ErrorHandler.h"
#include "llvm/BinaryFormat/ELF.h"
#include "llvm/Support/Endian.h"

using namespace llvm;
using namespace llvm::object;
using namespace llvm::support::endian;
using namespace llvm::ELF;
using namespace lld;
using namespace lld::elf;

namespace {
class M68k final : public TargetInfo {
public:
  M68k(Ctx &);
  RelExpr getRelExpr(RelType type, const Symbol &s,
                     const uint8_t *loc) const override;
  RelType getDynRel(RelType type) const override;
  int64_t getImplicitAddend(const uint8_t *buf, RelType type) const override;
  void writeGotHeader(uint8_t *buf) const override;
  void writeGotPltHeader(uint8_t *buf) const override;
  void writeGotPlt(uint8_t *buf, const Symbol &sym) const override;
  void writeIplt(uint8_t *buf, const Symbol &sym, uint64_t addr) const override;
  void writePltHeader(uint8_t *buf) const override;
  void writePlt(uint8_t *buf, const Symbol &sym, uint64_t addr) const override;
  void relocate(uint8_t *loc, const Relocation &rel,
                uint64_t val) const override;
  template <class ELFT, class RelTy>
  void scanSectionImpl(InputSectionBase &sec, Relocs<RelTy> rels,
                       unsigned shard);
  void scanSection(InputSectionBase &sec, unsigned shard) override {
    elf::scanSection1<M68k, ELF32BE>(*this, sec, shard);
  }
};
} // namespace

M68k::M68k(Ctx &ctx) : TargetInfo(ctx) {
  // ILLEGAL; ILLEGAL
  trapInstr = {0x4a, 0xfc, 0x4a, 0xfc};
  gotEntrySize = 4;
  // The standard GOT has an unrelocated _DYNAMIC word at its base. The
  // opt-in multigot layout uses per-object bases within the slot arrays.
  if (ctx.arg.isPic && !ctx.arg.m68kMultiGot)
    gotHeaderEntriesNum = 1;
  pltHeaderSize = 20;
  pltEntrySize = 20;
  ipltEntrySize = 8;
  if (ctx.arg.emulation == "m68kchickenos")
    iRelativeRel = R_68K_CHICKENOS_IRELATIVE;

  copyRel = R_68K_COPY;
  gotRel = R_68K_GLOB_DAT;
  pltRel = R_68K_JMP_SLOT;
  relativeRel = R_68K_RELATIVE;
  symbolicRel = R_68K_32;
  tlsGotRel = R_68K_TLS_TPREL32;
  tlsModuleIndexRel = R_68K_TLS_DTPMOD32;
  tlsOffsetRel = R_68K_TLS_DTPREL32;
}

bool elf::validateM68kIfunc(Ctx &ctx, RelType type, const Symbol &target) {
  if (type == R_68K_NONE || !target.isGnuIFunc())
    return true;
  // The generic ifunc-noplt path can emit a symbol-zero relocation for a
  // local ifunc, which neither identifies the resolver nor is valid here.
  if (ctx.arg.zIfuncNoplt) {
    Err(ctx) << "M68k does not support -z ifunc-noplt";
    return false;
  }
  if (!target.isPreemptible && ctx.arg.androidPackDynRelocs) {
    Err(ctx) << "M68k IFUNC does not support Android packed relocations";
    return false;
  }
  if (!ctx.target->iRelativeRel) {
    Err(ctx) << "M68k does not support GNU IFUNC symbol " << &target
             << " without -m m68kchickenos and a matching runtime";
    return false;
  }
  return true;
}

template <class ELFT, class RelTy>
void M68k::scanSectionImpl(InputSectionBase &sec, Relocs<RelTy> rels,
                           unsigned shard) {
  RelocScan rs(ctx, &sec, shard);
  sec.relocations.reserve(rels.size());
  for (auto it = rels.begin(); it != rels.end(); ++it) {
    const RelTy &rel = *it;
    RelType type = rel.getType(false);
    int64_t addend = rs.getAddend<ELFT>(rel, type);
    Symbol &target = sec.getFile<ELFT>()->getSymbol(rel.getSymbol(false));
    if (!validateM68kIfunc(ctx, type, target))
      continue;
    if (type == R_68K_TLS_LE8 || type == R_68K_TLS_LE16 ||
        type == R_68K_TLS_LE32) {
      uint32_t symIdx = rel.getSymbol(false);
      Symbol &sym = sec.getFile<ELFT>()->getSymbol(symIdx);
      if (rs.checkTlsLe(rel.r_offset, sym, type))
        continue;
    }
    // A symbol-free narrow absolute dynamic relocation cannot incorporate the
    // load bias. Reject it rather than emitting a relocation against dynsym 0.
    if (ctx.arg.isPic && (type == R_68K_8 || type == R_68K_16)) {
      Symbol &sym = sec.getFile<ELFT>()->getSymbol(rel.getSymbol(false));
      if (!sym.isPreemptible && !isAbsolute(sym)) {
        Err(ctx) << "relocation " << type
                 << " against a local symbol is not supported in PIC output";
        continue;
      }
    }
    // GOT32O/GOT16O/GOT8O select a symbol's slot; GNU ignores A.
    if (type == R_68K_GOTOFF8 || type == R_68K_GOTOFF16 ||
        type == R_68K_GOTOFF32)
      addend = 0;
    bool isIE = type == R_68K_TLS_IE8 || type == R_68K_TLS_IE16 ||
                type == R_68K_TLS_IE32;
    bool isGD = type == R_68K_TLS_GD8 || type == R_68K_TLS_GD16 ||
                type == R_68K_TLS_GD32;
    bool isLD = type == R_68K_TLS_LDM8 || type == R_68K_TLS_LDM16 ||
                type == R_68K_TLS_LDM32;
    if (!isIE && !isGD && !isLD) {
      rs.scan<ELFT, RelTy>(it, type, addend);
      continue;
    }
    uint32_t symIdx = rel.getSymbol(false);
    Symbol &sym = sec.getFile<ELFT>()->getSymbol(symIdx);
    if (sym.isUndefined() && symIdx != 0 &&
        rs.maybeReportUndefined(cast<Undefined>(sym), rel.r_offset))
      continue;
    // These relocations address GOT entries, not the TLS object plus the
    // input addend. The M68k ABI ignores their addends; LDO/LE retain theirs.
    addend = 0;
    // There is no instruction relaxation here: keep the GOT-based sequences.
    if (isIE)
      rs.handleTlsIe<false>(R_GOT_OFF, type, rel.r_offset, addend, sym);
    else if (isGD)
      rs.handleTlsGd(R_TLSGD_GOT, R_NONE, R_NONE, type, rel.r_offset, addend,
                     sym);
    else {
      ctx.needsTlsLd.store(true, std::memory_order_relaxed);
      sec.addReloc({R_TLSLD_GOT, type, rel.r_offset, addend, &sym});
    }
  }
}

RelExpr M68k::getRelExpr(RelType type, const Symbol &s,
                         const uint8_t *loc) const {
  switch (type) {
  case R_68K_NONE:
  case R_68K_GNU_VTINHERIT:
  case R_68K_GNU_VTENTRY:
    return R_NONE;
  case R_68K_8:
  case R_68K_16:
  case R_68K_32:
    return R_ABS;
  case R_68K_PC8:
  case R_68K_PC16:
  case R_68K_PC32:
    return R_PC;
  case R_68K_GOTPCREL8:
  case R_68K_GOTPCREL16:
  case R_68K_GOTPCREL32:
    // GNU M68k uses this spelling to materialize the GOT base itself. Other
    // symbols name GOT slots, not the addresses stored in those slots.
    if (!s.isLocal() && s.getName() == "_GLOBAL_OFFSET_TABLE_")
      return R_GOTONLY_PC;
    return R_GOT_PC;
  case R_68K_GOTOFF8:
  case R_68K_GOTOFF16:
  case R_68K_GOTOFF32:
    return R_GOT_OFF;
  case R_68K_PLT8:
  case R_68K_PLT16:
  case R_68K_PLT32:
    return R_PLT_PC;
  case R_68K_PLTOFF8:
  case R_68K_PLTOFF16:
  case R_68K_PLTOFF32:
    return R_PLT_GOTREL;
  case R_68K_TLS_LE8:
  case R_68K_TLS_LE16:
  case R_68K_TLS_LE32:
    return R_TPREL;
  case R_68K_TLS_LDO8:
  case R_68K_TLS_LDO16:
  case R_68K_TLS_LDO32:
    return R_DTPREL;
  default:
    Err(ctx) << getErrorLoc(ctx, loc) << "unsupported M68k relocation "
             << type;
    return R_NONE;
  }
}

RelType M68k::getDynRel(RelType type) const {
  switch (type) {
  case R_68K_8:
  case R_68K_16:
  case R_68K_32:
  case R_68K_PC8:
  case R_68K_PC16:
  case R_68K_PC32:
    return type;
  default:
    return R_68K_NONE;
  }
}

int64_t M68k::getImplicitAddend(const uint8_t *buf, RelType type) const {
  switch (type) {
  case R_68K_NONE:
  case R_68K_GLOB_DAT:
  case R_68K_JMP_SLOT:
    return 0;
  case R_68K_8:
  case R_68K_PC8:
    return SignExtend64<8>(*buf);
  case R_68K_16:
  case R_68K_PC16:
    return SignExtend64<16>(read16be(buf));
  case R_68K_32:
  case R_68K_PC32:
  case R_68K_RELATIVE:
  case R_68K_TLS_DTPMOD32:
  case R_68K_TLS_DTPREL32:
  case R_68K_TLS_TPREL32:
    return SignExtend64<32>(read32be(buf));
  default:
    return TargetInfo::getImplicitAddend(buf, type);
  }
}

void M68k::writeGotHeader(uint8_t *buf) const {
  if (gotHeaderEntriesNum)
    write32be(buf, ctx.in.dynamic->getVA());
}

void M68k::writeGotPltHeader(uint8_t *buf) const {
  write32be(buf, ctx.in.dynamic->getVA());
}

void M68k::writeGotPlt(uint8_t *buf, const Symbol &sym) const {
  write32be(buf, sym.getPltVA(ctx) + 8);
}

void M68k::writePltHeader(uint8_t *buf) const {
  // The PC base of each full extension word is at instruction + 2.
  const uint8_t code[] = {0x2f, 0x3b, 0x01, 0x70, 0, 0, 0, 0, 0x4e, 0xfb,
                          0x01, 0x71, 0,    0,    0, 0, 0, 0, 0,    0};
  memcpy(buf, code, sizeof(code));
  uint64_t plt = ctx.in.plt->getVA(), got = ctx.in.gotPlt->getVA();
  write32be(buf + 4, got + 4 - (plt + 2));
  write32be(buf + 12, got + 8 - (plt + 10));
}

void M68k::writeIplt(uint8_t *buf, const Symbol &sym, uint64_t addr) const {
  // JMP ([PC + 32-bit displacement]); the IGOT slot is resolved eagerly.
  const uint8_t code[] = {0x4e, 0xfb, 0x01, 0x71, 0, 0, 0, 0};
  memcpy(buf, code, sizeof(code));
  write32be(buf + 4, sym.getGotPltVA(ctx) - (addr + 2));
}

void M68k::writePlt(uint8_t *buf, const Symbol &sym, uint64_t addr) const {
  const uint8_t code[] = {0x4e, 0xfb, 0x01, 0x71, 0,    0,    0, 0, 0x2f, 0x3c,
                          0,    0,    0,    0,    0x60, 0xff, 0, 0, 0,    0};
  memcpy(buf, code, sizeof(code));
  write32be(buf + 4, sym.getGotPltVA(ctx) - (addr + 2));
  write32be(buf + 10, ctx.in.relaPlt->entsize * sym.getPltIdx(ctx));
  write32be(buf + 16, ctx.in.plt->getVA() - (addr + 16));
}

void M68k::relocate(uint8_t *loc, const Relocation &rel, uint64_t val) const {
  switch (rel.type) {
  case R_68K_NONE:
  case R_68K_GNU_VTINHERIT:
  case R_68K_GNU_VTENTRY:
    return;

  case R_68K_8:
    checkIntUInt(ctx, loc, val, 8, rel);
    *loc = val;
    return;
  case R_68K_16:
    checkIntUInt(ctx, loc, val, 16, rel);
    write16be(loc, val);
    return;
  case R_68K_32:
    checkIntUInt(ctx, loc, val, 32, rel);
    write32be(loc, val);
    return;

  case R_68K_PC8:
  case R_68K_TLS_LE8:
  case R_68K_TLS_IE8:
  case R_68K_TLS_GD8:
  case R_68K_TLS_LDM8:
  case R_68K_GOTPCREL8:
  case R_68K_GOTOFF8:
  case R_68K_PLT8:
  case R_68K_PLTOFF8:
    checkInt(ctx, loc, val, 8, rel);
    *loc = val;
    return;
  case R_68K_PC16:
  case R_68K_TLS_LE16:
  case R_68K_TLS_IE16:
  case R_68K_TLS_GD16:
  case R_68K_TLS_LDM16:
  case R_68K_GOTPCREL16:
  case R_68K_GOTOFF16:
  case R_68K_PLT16:
  case R_68K_PLTOFF16:
    checkInt(ctx, loc, val, 16, rel);
    write16be(loc, val);
    return;
  case R_68K_PC32:
  case R_68K_TLS_LE32:
  case R_68K_TLS_IE32:
  case R_68K_TLS_GD32:
  case R_68K_TLS_LDM32:
  case R_68K_GOTPCREL32:
  case R_68K_GOTOFF32:
  case R_68K_PLT32:
  case R_68K_PLTOFF32:
    checkInt(ctx, loc, val, 32, rel);
    write32be(loc, val);
    return;
  case R_68K_TLS_LDO8:
    val -= 0x8000;
    checkInt(ctx, loc, val, 8, rel);
    *loc = val;
    return;
  case R_68K_TLS_LDO16:
    val -= 0x8000;
    checkInt(ctx, loc, val, 16, rel);
    write16be(loc, val);
    return;
  case R_68K_TLS_LDO32:
  case R_68K_TLS_DTPREL32:
    val -= 0x8000;
    checkInt(ctx, loc, val, 32, rel);
    write32be(loc, val);
    return;
  default:
    Err(ctx) << getErrorLoc(ctx, loc) << "unsupported M68k relocation "
             << rel.type;
  }
}

void elf::setM68kTargetInfo(Ctx &ctx) { ctx.target.reset(new M68k(ctx)); }
