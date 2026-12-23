//===- VAX.cpp ------------------------------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
// LLD ELF backend for VAX (little-endian). Supports dynamic GOT/PLT
// relocations, static relocations and relocation-free ET_DYN/PIE output:
//   R_VAX_32/16/8 (absolute), R_VAX_PC32/PC16/PC8 (PC-relative, relative to
//   the end of the patched field per binutils semantics), plus direct/static
//   R_VAX_GOT32 and R_VAX_PLT32 forms.
//===----------------------------------------------------------------------===//

#include "RelocScan.h"
#include "Symbols.h"
#include "SyntheticSections.h"
#include "Target.h"
#include "llvm/ADT/DenseMap.h"
#include "llvm/ADT/DenseSet.h"
#include "lld/Common/ErrorHandler.h"
#include "llvm/BinaryFormat/ELF.h"
#include "llvm/Support/Endian.h"
#include <mutex>

using namespace llvm;
using namespace llvm::object;
using namespace llvm::support::endian;
using namespace llvm::ELF;
using namespace lld;
using namespace lld::elf;

namespace {
class VAX final : public TargetInfo {
public:
  VAX(Ctx &);
  RelType getDynRel(RelType type) const override;
  int64_t getImplicitAddend(const uint8_t *buf, RelType type) const override;
  RelExpr getRelExpr(RelType type, const Symbol &s,
                     const uint8_t *loc) const override;
  void writeGotPltHeader(uint8_t *buf) const override;
  void writeGotPlt(uint8_t *buf, const Symbol &sym) const override;
  void writePltHeader(uint8_t *buf) const override;
  void writePlt(uint8_t *buf, const Symbol &sym,
                uint64_t pltEntryAddr) const override;
  template <class ELFT, class RelTy>
  void scanSectionImpl(InputSectionBase &sec, Relocs<RelTy> rels,
                       unsigned shard);
  void scanSection(InputSectionBase &sec, unsigned shard) override;
  void finalizeRelocScan() override;
  void relocate(uint8_t *loc, const Relocation &rel,
                uint64_t val) const override;

  int64_t gotAddend(const Symbol &sym) const;
  int64_t pltAddend(const Symbol &sym) const;

private:
  void recordAddend(DenseMap<const Symbol *, int64_t> &addends,
                    DenseSet<const Symbol *> &conflicts, const Symbol &sym,
                    int64_t addend);

  std::mutex addendMutex;
  DenseMap<const Symbol *, int64_t> gotAddends;
  DenseMap<const Symbol *, int64_t> pltAddends;
  DenseSet<const Symbol *> conflictingGotAddends;
  DenseSet<const Symbol *> conflictingPltAddends;
  DenseSet<const Symbol *> invalidPltAddends;
};
} // namespace

VAX::VAX(Ctx &ctx) : TargetInfo(ctx) {
  // VAX HALT; HALT (matches M68k backend's ILLEGAL; ILLEGAL convention).
  trapInstr = {0x00, 0x00, 0x00, 0x00};
  gotEntrySize = 4;

  copyRel = R_VAX_COPY;
  gotRel = R_VAX_GLOB_DAT;
  pltRel = R_VAX_JMP_SLOT;
  relativeRel = R_VAX_RELATIVE;
  symbolicRel = R_VAX_32;
  tlsGotRel = R_VAX_TPREL32;
  tlsModuleIndexRel = R_VAX_DTPMOD32;
  tlsOffsetRel = R_VAX_DTPREL32;
  pltHeaderSize = 12;
  pltEntrySize = 12;
  gotPltHeaderEntriesNum = 3;
}

RelType VAX::getDynRel(RelType type) const {
  switch (type) {
  case R_VAX_8:
  case R_VAX_16:
  case R_VAX_32:
  case R_VAX_PC8:
  case R_VAX_PC16:
  case R_VAX_PC32:
  case R_VAX_DTPREL32:
    return type;
  default:
    return 0;
  }
}

int64_t VAX::getImplicitAddend(const uint8_t *buf, RelType type) const {
  switch (type) {
  case R_VAX_8:
  case R_VAX_PC8:
    return static_cast<int8_t>(*buf);
  case R_VAX_16:
  case R_VAX_PC16:
    return static_cast<int16_t>(read16le(buf));
  case R_VAX_32:
  case R_VAX_PC32:
  case R_VAX_GOT32:
  case R_VAX_PLT32:
  case R_VAX_GLOB_DAT:
  case R_VAX_JMP_SLOT:
  case R_VAX_RELATIVE:
  case R_VAX_TPREL32:
  case R_VAX_GOTTPREL32:
  case R_VAX_TLSGD32:
  case R_VAX_DTPMOD32:
  case R_VAX_DTPREL32:
    return static_cast<int32_t>(read32le(buf));
  default:
    return 0;
  }
}

void VAX::writeGotPltHeader(uint8_t *buf) const {
  write32le(buf, ctx.in.dynamic->getVA());
}

void VAX::writeGotPlt(uint8_t *buf, const Symbol &sym) const {
  write32le(buf, sym.getPltVA(ctx) + pltAddend(sym));
}

void VAX::writePltHeader(uint8_t *buf) const {
  // The first instruction loads the resolver cookie from .got.plt[1]. The
  // second loads the resolver address from .got.plt[2]. Both displacements use
  // the end of their 32-bit fields as the PC base.
  const uint8_t code[] = {0xdd, 0xef, 0x12, 0x11, 0, 0,
                          0x17, 0xff, 0x10, 0x11, 0, 0};
  memcpy(buf, code, sizeof(code));
  const uint64_t plt = ctx.in.plt->getVA();
  const uint64_t gotPlt = ctx.in.gotPlt->getVA();
  write32le(buf + 2, gotPlt + 4 - (plt + 6));
  write32le(buf + 8, gotPlt + 8 - (plt + 12));
}

void VAX::writePlt(uint8_t *buf, const Symbol &sym,
                   uint64_t pltEntryAddr) const {
  const uint8_t code[] = {0xfc, 0x0f, 0x16, 0xef, 0, 0,
                          0,    0,    0,    0,    0, 0};
  memcpy(buf, code, sizeof(code));
  write32le(buf + 4, ctx.in.plt->getVA() - (pltEntryAddr + 8));
  write32le(buf + 8, ctx.in.relaPlt->entsize * sym.getPltIdx(ctx));
}

void VAX::recordAddend(DenseMap<const Symbol *, int64_t> &addends,
                       DenseSet<const Symbol *> &conflicts,
                       const Symbol &sym, int64_t addend) {
  std::lock_guard<std::mutex> lock(addendMutex);
  auto [it, inserted] = addends.try_emplace(&sym, addend);
  if (!inserted && it->second != addend)
    conflicts.insert(&sym);
}

template <class ELFT, class RelTy>
void VAX::scanSectionImpl(InputSectionBase &sec, Relocs<RelTy> rels,
                          unsigned shard) {
  RelocScan rs(ctx, &sec, shard);
  sec.relocations.reserve(rels.size());
  for (auto it = rels.begin(); it != rels.end(); ++it) {
    const RelTy &rel = *it;
    RelType type = rel.getType(false);
    int64_t addend = rs.getAddend<ELFT>(rel, type);
    if (type != R_VAX_GOTTPREL32 && type != R_VAX_TLSGD32 &&
        type != R_VAX_DTPMOD32) {
      rs.scan<ELFT, RelTy>(it, type, addend);
      continue;
    }

    uint32_t symIdx = rel.getSymbol(false);
    Symbol &sym = sec.getFile<ELFT>()->getSymbol(symIdx);
    if (sym.isUndefined() && symIdx != 0 &&
        rs.maybeReportUndefined(cast<Undefined>(sym), rel.r_offset))
      continue;
    if (!sym.isTls() || addend != 0) {
      Err(ctx) << sec.getLocation(rel.r_offset) << ": " << type
               << " requires a TLS symbol and zero addend";
      continue;
    }
    // Keep the original sequences. There is no IE/GD instruction relaxation
    // on VAX, and the GOT slots contain the symbol's offset or descriptor.
    if (type == R_VAX_GOTTPREL32) {
      rs.handleTlsIe<false>(R_GOT_PC, type, rel.r_offset, 0, sym);
    } else if (type == R_VAX_TLSGD32) {
      rs.handleTlsGd(R_TLSGD_PC, R_NONE, R_NONE, type, rel.r_offset, 0, sym);
    } else if (!ctx.arg.shared && !sym.isPreemptible) {
      sec.addReloc({R_ADDEND, type, rel.r_offset, 1, &sym});
    } else if (!(sec.flags & SHF_WRITE)) {
      Err(ctx) << sec.getLocation(rel.r_offset)
               << ": dynamic R_VAX_DTPMOD32 requires a writable section";
    } else if (sym.isPreemptible) {
      ctx.in.relaDyn->addReloc<true>(
          {type, &sec, rel.r_offset, true, sym, 0, R_ADDEND}, shard);
    } else {
      ctx.in.relaDyn->addReloc<true>({type, &sec, rel.r_offset}, shard);
    }
  }
}

void VAX::scanSection(InputSectionBase &sec, unsigned shard) {
  elf::scanSection1<VAX, ELF32LE>(*this, sec, shard);
  for (const Relocation &rel : sec.relocs()) {
    if (rel.type == R_VAX_GOT32 && rel.expr == R_GOT_PC)
      recordAddend(gotAddends, conflictingGotAddends, *rel.sym, rel.addend);
    else if ((rel.type == R_VAX_PLT32 || rel.type == R_VAX_PC32) &&
             rel.expr == R_GOTPLT_PC) {
      if (rel.addend != 0 && rel.addend != 2) {
        std::lock_guard<std::mutex> lock(addendMutex);
        invalidPltAddends.insert(rel.sym);
      }
      recordAddend(pltAddends, conflictingPltAddends, *rel.sym, rel.addend);
    }
  }
}

void VAX::finalizeRelocScan() {
  for (const Symbol *sym : conflictingGotAddends)
    Err(ctx) << "conflicting VAX R_VAX_GOT32 addends for symbol "
             << sym->getName();
  for (const Symbol *sym : conflictingPltAddends)
    Err(ctx) << "conflicting VAX PLT/GOTPLT call addends for symbol "
             << sym->getName();
  for (const Symbol *sym : invalidPltAddends)
    Err(ctx) << "unsupported VAX PLT/GOTPLT call addend for symbol "
             << sym->getName() << " (only 0 and 2 are supported)";
}

int64_t VAX::gotAddend(const Symbol &sym) const {
  auto it = gotAddends.find(&sym);
  return it == gotAddends.end() ? 0 : it->second;
}

int64_t VAX::pltAddend(const Symbol &sym) const {
  auto it = pltAddends.find(&sym);
  return it == pltAddends.end() ? 0 : it->second;
}

RelExpr VAX::getRelExpr(RelType type, const Symbol &s,
                        const uint8_t *loc) const {
  switch (type) {
  case R_VAX_NONE:
  case R_VAX_GNU_VTINHERIT:
  case R_VAX_GNU_VTENTRY:
    return R_NONE;
  case R_VAX_32:
  case R_VAX_16:
  case R_VAX_8:
    return R_ABS;
  case R_VAX_DTPREL32:
    if (s.isTls())
      return R_DTPREL;
    Err(ctx) << getErrorLoc(ctx, loc) << "R_VAX_DTPREL32 requires a TLS symbol";
    return R_NONE;
  case R_VAX_GOTTPREL32:
    return R_GOT_PC;
  case R_VAX_TLSGD32:
    return R_TLSGD_PC;
  case R_VAX_TPREL32:
    if (ctx.arg.shared || s.isPreemptible || s.type != STT_TLS) {
      Err(ctx) << getErrorLoc(ctx, loc)
               << "R_VAX_TPREL32 requires a non-preemptible TLS symbol in an executable";
      return R_NONE;
    }
    return R_TPREL;
  case R_VAX_PC32:
    if (s.isGnuIFunc()) {
      Err(ctx) << getErrorLoc(ctx, loc)
               << "VAX does not support GNU IFUNC PC32 relocations";
      return R_NONE;
    }
    // A non-PIC executable may contain a direct CALLS reference to a
    // preemptible function from a DSO. As with PLT32, route it through the
    // GOTPLT slot so -z now can resolve the call without a text relocation.
    if (!ctx.arg.isPic && !ctx.arg.shared && s.isShared() &&
        s.isPreemptible && s.isFunc())
      return R_GOTPLT_PC;
    return R_PC;
  case R_VAX_PC16:
  case R_VAX_PC8:
    return R_PC;
  case R_VAX_PLT32:
    if (s.isGnuIFunc()) {
      Err(ctx) << getErrorLoc(ctx, loc)
               << "VAX does not support GNU IFUNC PLT relocations";
      return R_NONE;
    }
    // VAX CALLS sites use a GOTPLT slot for preemptible calls. Generic
    // relocation scanning folds local R_PLT_PC references back to R_PC.
    return s.isPreemptible ? R_GOTPLT_PC : R_PLT_PC;
  case R_VAX_GOT32:
    if (s.isGnuIFunc()) {
      Err(ctx) << getErrorLoc(ctx, loc)
               << "VAX does not support GNU IFUNC GOT relocations";
      return R_NONE;
    }
    // Local hidden references keep the direct 0xef form. Preemptible symbols
    // and PIC absolute/undefined weak references use one canonical GOT slot.
    if (s.isPreemptible ||
        (ctx.arg.isPic && isAbsolute(s) && !s.scriptDefined))
      return R_GOT_PC;
    return R_PC;
  default:
    Err(ctx) << getErrorLoc(ctx, loc) << "unsupported VAX relocation "
             << type;
    return R_NONE;
  }
}

int64_t elf::getVAXGotAddend(Ctx &ctx, const Symbol &sym) {
  return static_cast<VAX &>(*ctx.target).gotAddend(sym);
}

int64_t elf::getVAXPltAddend(Ctx &ctx, const Symbol &sym) {
  return static_cast<VAX &>(*ctx.target).pltAddend(sym);
}

void VAX::relocate(uint8_t *loc, const Relocation &rel, uint64_t val) const {
  switch (rel.type) {
  case R_VAX_NONE:
  case R_VAX_GNU_VTINHERIT:
  case R_VAX_GNU_VTENTRY:
    return;
  case R_VAX_8:
    checkIntUInt(ctx, loc, val, 8, rel);
    *loc = (uint8_t)val;
    return;
  case R_VAX_16:
    checkIntUInt(ctx, loc, val, 16, rel);
    write16le(loc, val);
    return;
  case R_VAX_32:
  case R_VAX_TPREL32:
  case R_VAX_DTPMOD32:
  case R_VAX_DTPREL32:
    // VAX addresses are 32 bits; absolute relocations keep the low 32 bits,
    // including when the linker represents a high address as sign-extended.
    write32le(loc, val);
    return;
  case R_VAX_PC8:
    val -= 1;
    checkInt(ctx, loc, val, 8, rel);
    *loc = (uint8_t)val;
    return;
  case R_VAX_PC16:
    val -= 2;
    checkInt(ctx, loc, val, 16, rel);
    write16le(loc, val);
    return;
  case R_VAX_GOTTPREL32:
  case R_VAX_TLSGD32:
    // The IE operand reads a GOT word; the GD operand takes the address of
    // a GOT pair. Both already use the correct non-deferred PC-relative mode.
    if (rel.offset == 0 || loc[-1] != 0xef) {
      Err(ctx) << getErrorLoc(ctx, loc)
               << "invalid VAX TLS GOT operand";
      return;
    }
    write32le(loc, val - 4);
    return;
  case R_VAX_PC32:
  case R_VAX_GOT32:
  case R_VAX_PLT32:
    // Dynamic GOT and GOTPLT references target one canonical slot per symbol;
    // their addend is carried by the slot relocation/value instead of each
    // call site.
    if (rel.expr == R_GOT_PC || rel.expr == R_GOTPLT_PC) {
      if (rel.offset == 0 || loc[-1] != 0xef) {
        Err(ctx) << getErrorLoc(ctx, loc)
                 << "invalid VAX indirect operand for dynamic GOT relocation";
        return;
      }
      loc[-1] = 0xff;
      val -= rel.addend;
    }
    // These relocations encode a full-width displacement from the end of the
    // field. The displacement wraps in the 32-bit address space, as GNU ld
    // does.
    val -= 4;
    write32le(loc, val);
    return;
  default:
    Err(ctx) << getErrorLoc(ctx, loc) << "unsupported VAX relocation "
             << rel.type;
  }
}

void elf::setVAXTargetInfo(Ctx &ctx) { ctx.target.reset(new VAX(ctx)); }
