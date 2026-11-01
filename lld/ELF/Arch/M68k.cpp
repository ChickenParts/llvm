//===- M68k.cpp -----------------------------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "RelocScan.h"
#include "Symbols.h"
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

  copyRel = R_68K_COPY;
  gotRel = R_68K_GLOB_DAT;
  pltRel = R_68K_JMP_SLOT;
  relativeRel = R_68K_RELATIVE;
  symbolicRel = R_68K_32;
  tlsGotRel = R_68K_TLS_TPREL32;
  tlsModuleIndexRel = R_68K_TLS_DTPMOD32;
  tlsOffsetRel = R_68K_TLS_DTPREL32;

  if (ctx.arg.shared || ctx.arg.pie)
    Err(ctx) << "M68k ELF shared objects and PIE are not supported";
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
    return R_GOT_PC;
  case R_68K_GOTOFF8:
  case R_68K_GOTOFF16:
  case R_68K_GOTOFF32:
    return R_GOTREL;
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
