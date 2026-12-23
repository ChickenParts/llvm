//===- IA16.cpp -----------------------------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// IA-16 is a 16-bit x86 target (8086/80186/80286). This provides linker
// support for GNU-compatible IA-16 ELF objects and DOS-oriented output formats.
// GNU IA-16 reuses the EM_386 ELF identity and extends the R_386 relocation
// namespace with segmented-address relocation types.
//
//===----------------------------------------------------------------------===//

#include "OutputSections.h"
#include "IA16Segelf.h"
#include "RelocScan.h"
#include "SymbolTable.h"
#include "Symbols.h"
#include "Target.h"
#include "llvm/ADT/DenseMap.h"
#include "llvm/ADT/DenseSet.h"
#include "llvm/BinaryFormat/ELF.h"
#include "llvm/BinaryFormat/IA16.h"
#include "llvm/Support/Endian.h"
#include <cassert>
#include <limits>
#include <optional>

using namespace llvm;
using namespace llvm::object;
using namespace llvm::support::endian;
using namespace llvm::ELF;
using namespace lld;
using namespace lld::elf;

namespace {
class IA16 final : public TargetInfo {
public:
  IA16(Ctx &ctx);
  RelExpr getRelExpr(RelType type, const Symbol &s,
                     const uint8_t *loc) const override;
  int64_t getImplicitAddend(const uint8_t *buf, RelType type) const override;
  void scanSectionImpl(InputSection &sec, ArrayRef<Elf_Rela> rels,
                       unsigned shard) override;
  void relocate(uint8_t *loc, const Relocation &rel,
                uint64_t val) const override;
  void relocateAlloc(InputSection &sec, uint8_t *buf) const override;
};
} // namespace

IA16::IA16(Ctx &ctx) : TargetInfo(ctx) {
  trapInstr = {0xcc, 0xcc, 0xcc, 0xcc};
  symbolicRel = R_386_16;
  defaultMaxPageSize = 1;
  defaultCommonPageSize = 1;
  defaultImageBase = 0;
}

static bool isUndefinedSegmentAux(RelType type, const Symbol &sym) {
  return sym.isUndefined() && sym.getName().ends_with("!") &&
         (type == R_386_SUB16 || type == R_386_SUB32 ||
          type == R_386_SEG16 || type == R_386_SEGRELATIVE);
}

static std::optional<uint64_t> getSyntheticSegmentBase(const Symbol &sym) {
  if (OutputSection *osec = sym.getOutputSection())
    return osec->addr;
  // An absent weak primary is the null address, including its synthesized
  // paragraph companion (for example Newlib's optional __heaplen_val).
  if (sym.isDefined() || sym.isUndefWeak())
    return 0;
  return std::nullopt;
}

static bool isMZSectionCompanion(const Symbol &sym) {
  if (!sym.isDefined())
    return false;
  const auto *defined = cast<Defined>(&sym);
  return defined->section && defined->section->name().ends_with("!");
}

static bool isSectionBackedSegelfCompanion(const Symbol &sym) {
  const auto *defined = dyn_cast<Defined>(&sym);
  return defined && defined->section &&
         (defined->section->name().ends_with("!") ||
          defined->section->name().ends_with("&"));
}

static bool isMZSegmentCompanion(const Symbol &sym) {
  return sym.getName().ends_with("!") || isMZSectionCompanion(sym);
}

struct FixedSegmentLayout {
  uint64_t selector;
  uint64_t offsetOrigin;
};

// The script names metadata by the primary output section, not by the
// companion section which may be placed elsewhere or shared by several inputs.
static const OutputSection *getCompanionPrimary(Ctx &ctx, const Symbol &aux) {
  if (!ctx.arg.oFormatMZ && !ctx.arg.oFormatNE)
    if (const Symbol *target = getIA16SegelfCommonBSSCompanion(ctx, aux))
      return target->getOutputSection();

  if (isMZSectionCompanion(aux)) {
    const auto *defined = cast<Defined>(&aux);
    const OutputSection *result = nullptr;
    for (const InputSection *primary :
         getIA16SegelfPrimarySections(*defined->section)) {
      const OutputSection *candidate = primary->getOutputSection();
      if (!candidate)
        continue;
      if (result && result != candidate)
        return nullptr;
      result = candidate;
    }
    if (result)
      return result;

    // A legacy companion may match multiple primaries. It still has a
    // well-defined output section when every live candidate lands in the
    // same one; use that shared section without choosing a particular input.
    for (const InputSection *primary :
         getIA16SegelfPrimaryCandidates(*defined->section)) {
      const OutputSection *candidate = primary->getOutputSection();
      if (!candidate)
        continue;
      if (result && result != candidate)
        return nullptr;
      result = candidate;
    }
    return result;
  }
  if (aux.getName().ends_with("!") && !aux.isLocal())
    if (Symbol *primary = ctx.symtab->find(aux.getName().drop_back()))
      return primary->getOutputSection();
  return nullptr;
}

// A shared SEGELF companion cannot choose between different fixed layouts.
// Without fixed metadata, retain the ordinary GNU companion arithmetic.
static bool hasAmbiguousFixedCompanion(Ctx &ctx, const Symbol &aux) {
  if (!isMZSectionCompanion(aux))
    return false;
  const auto *defined = cast<Defined>(&aux);
  if (!getIA16SegelfPrimarySections(*defined->section).empty())
    return false;
  auto candidates = getIA16SegelfPrimaryCandidates(*defined->section);
  if (candidates.size() < 2)
    return false;

  const OutputSection *first = nullptr;
  bool ambiguous = false, hasFixed = false;
  for (const InputSection *primary : candidates) {
    const OutputSection *osec = primary->getOutputSection();
    if (!osec)
      continue;
    if (first && first != osec)
      ambiguous = true;
    first = osec;
    hasFixed |= ctx.symtab->find(("__ia16_selector_" + osec->name).str()) ||
                ctx.symtab->find(("__ia16_offset_origin_" + osec->name).str());
  }
  return ambiguous && hasFixed;
}

// In an MZ image a section-backed `foo!` companion identifies foo's segment.
// Its SEG16 value is the physical segment origin, while foo's VMA is already
// the 16-bit near offset. Absolute companions retain ordinary GNU arithmetic.
static std::optional<uint64_t> getMZSegmentOrigin(Ctx &ctx, const Symbol &aux,
                                                  const Symbol *target) {
  // Resolve a common symbol before treating its empty default BSS companion
  // as the segment anchor. Keep live primary associations and local
  // auxiliaries unchanged.
  if (!target)
    target = getIA16SegelfCommonBSSCompanion(ctx, aux);

  // A paired offset relocation identifies the actual primary even when more
  // than one input section shares a SEGELF companion spelling.
  if (target && target->isDefined() &&
      (aux.isUndefined() || aux.getOutputSection())) {
    if (OutputSection *osec = target->getOutputSection())
      if (osec->getLMA() >= osec->addr)
        return osec->getLMA() - osec->addr;
  }
  // Section-backed companions also include local-label auxiliaries emitted
  // by explicit .reloc directives. They need no global target lookup or
  // paired offset relocation; GC may have removed the original label.
  if (isMZSectionCompanion(aux)) {
    const auto *defined = cast<Defined>(&aux);
    // A companion denotes a primary section boundary, rather than the sink
    // that happens to contain the zero-sized metadata. Use the same explicit
    // association as section GC, including GNU's terminal '$' convention.
    auto Primaries = getIA16SegelfPrimarySections(*defined->section);
    const OutputSection *osec = nullptr;
    for (const InputSection *primary : Primaries) {
      const OutputSection *candidate = primary->getOutputSection();
      if (!candidate)
        continue;
      if (osec &&
          osec->getLMA() - osec->addr != candidate->getLMA() - candidate->addr)
        return std::nullopt;
      osec = candidate;
    }
    if (!osec && Primaries.empty()) {
      std::optional<uint64_t> candidateOrigin;
      auto Candidates = getIA16SegelfPrimaryCandidates(*defined->section);
      for (const InputSection *primary : Candidates) {
        const OutputSection *candidate = primary->getOutputSection();
        if (!candidate)
          continue;
        if (candidate->getLMA() < candidate->addr)
          return std::nullopt;
        uint64_t origin = candidate->getLMA() - candidate->addr;
        if (candidateOrigin && *candidateOrigin != origin)
          return std::nullopt;
        candidateOrigin = origin;
      }
      if (candidateOrigin)
        return candidateOrigin;
      if (Candidates.empty())
        osec = aux.getOutputSection();
    }
    if (!osec || osec->getLMA() < osec->addr)
      return std::nullopt;
    return osec->getLMA() - osec->addr;
  }

  if (!aux.getName().ends_with("!") ||
      (!aux.isUndefined() && !aux.getOutputSection()))
    return std::nullopt;

  if (!target) {
    // A local companion must use the target symbol paired with its offset
    // relocation. Looking up its spelling in the global table could select a
    // different same-named symbol from another input file.
    if (aux.isLocal())
      return std::nullopt;
    StringRef name = aux.getName();
    target = ctx.symtab->find(name.drop_back());
  }
  if (!target || !target->isDefined())
    return std::nullopt;

  OutputSection *osec = target->getOutputSection();
  if (!osec || osec->getLMA() < osec->addr)
    return std::nullopt;
  return osec->getLMA() - osec->addr;
}

RelExpr IA16::getRelExpr(RelType type, const Symbol &s,
                         const uint8_t *loc) const {
  switch (type) {
  case R_386_NONE:
    return R_NONE;
  case R_386_32:
  case R_386_16:
  case R_386_SUB16:
  case R_386_SUB32:
  case R_386_SEG16:
  case R_386_SEGRELATIVE:
  case R_386_8:
    return R_ABS;
  case R_386_IA16_PCREL16_CHECKED:
    if (ctx.arg.oFormatNE || ctx.arg.oFormatELKS || ctx.arg.oFormatOMF ||
        ctx.arg.oFormatROM || ctx.arg.isPic || s.isPreemptible) {
      Err(ctx) << getErrorLoc(ctx, loc)
               << "unsupported output for checked IA-16 near relocation";
      return R_NONE;
    }
    return R_PC;
  case R_386_PC32:
  case R_386_PC16:
  case R_386_PC8:
    return R_PC;
  default:
    Err(ctx) << getErrorLoc(ctx, loc) << "unknown IA-16 relocation (" << type
             << ") against symbol " << &s;
    return R_NONE;
  }
}

int64_t IA16::getImplicitAddend(const uint8_t *buf, RelType type) const {
  switch (type) {
  case R_386_32:
  case R_386_PC32:
    return SignExtend64<32>(read32le(buf));
  case R_386_16:
  case R_386_PC16:
  case R_386_IA16_PCREL16_CHECKED:
  case R_386_SEG16:
  case R_386_SEGRELATIVE:
    return SignExtend64<16>(read16le(buf));
  case R_386_8:
  case R_386_PC8:
    return SignExtend64<8>(*buf);
  case R_386_SUB16:
  case R_386_SUB32:
    // GNU IA-16 REL chains apply subtraction relocations after another
    // relocation at the same offset. The preceding result supplies the
    // minuend, not an implicit addend for the subtraction symbol.
    return 0;
  default:
    return 0;
  }
}

void IA16::scanSectionImpl(InputSection &sec, ArrayRef<Elf_Rela> rels,
                           unsigned shard) {
  RelocScan scanner(ctx, &sec, shard);
  sec.relocations.reserve(rels.size());

  for (const Elf_Rela &rel : rels) {
    const RelType type = rel.getType(false);
    const uint32_t symIdx = rel.getSymbol(false);
    Symbol &sym = sec.file->getSymbol(symIdx);
    const uint64_t offset = rel.r_offset;
    const int64_t addend = rel.r_addend;

    StringRef neName = sym.getName();
    if (neName.ends_with("!"))
      neName = neName.drop_back();
    if (ctx.arg.oFormatNE && sym.isUndefined() &&
        ctx.arg.neImports.contains(neName)) {
      RelExpr expr = getRelExpr(type, sym, sec.content().data() + offset);
      if (expr != R_NONE)
        sec.addReloc({expr, type, offset, addend, &sym});
      continue;
    }

    // LLVM may emit a reference to `foo!` without a definition-side auxiliary
    // section. Keep only that exact IA-16 relocation family for the ordered
    // evaluator below; ordinary undefined symbols retain generic diagnostics.
    if (isUndefinedSegmentAux(type, sym) ||
        (ctx.arg.oFormatNE && sym.isUndefined() &&
         sym.getName().ends_with("!") && type == R_386_SEGRELATIVE) ||
        (ctx.arg.oFormatMZ && sym.isDefined() &&
         (type == R_386_SEG16 || type == R_386_SEGRELATIVE))) {
      const RelExpr expr =
          getRelExpr(type, sym, sec.content().data() + offset);
      if (expr != R_NONE)
        sec.addReloc({expr, type, offset, addend, &sym});
      continue;
    }

    if (type == R_386_NONE)
      continue;
    if (sym.isUndefined() && symIdx != 0 &&
        scanner.maybeReportUndefined(cast<Undefined>(sym), offset))
      continue;

    const RelExpr expr =
        getRelExpr(type, sym, sec.content().data() + offset);
    if (expr == R_PC)
      scanner.processR_PC(type, offset, addend, sym);
    else if (expr != R_NONE)
      scanner.process(expr, type, offset, sym, addend);
  }
}

void IA16::relocate(uint8_t *loc, const Relocation &rel, uint64_t val) const {
  switch (rel.type) {
  case R_386_32:
    checkUInt(ctx, loc, val, 32, rel);
    write32le(loc, val);
    break;
  case R_386_PC32:
    checkInt(ctx, loc, val, 32, rel);
    write32le(loc, val);
    break;
  case R_386_16:
    checkIntUInt(ctx, loc, val, 16, rel);
    write16le(loc, val);
    break;
  case R_386_PC16:
    checkInt(ctx, loc, val, 16, rel);
    write16le(loc, val);
    break;
  case R_386_SUB16:
    write16le(loc, read16le(loc) - val);
    break;
  case R_386_SUB32:
    write32le(loc, read32le(loc) - val);
    break;
  case R_386_SEG16:
  case R_386_SEGRELATIVE:
    // Match GNU binutils: both relocation types shift the linear value right
    // by four before writing the 16-bit paragraph value.
    checkUInt(ctx, loc, val >> 4, 16, rel);
    write16le(loc, val >> 4);
    break;
  case R_386_8:
    checkIntUInt(ctx, loc, val, 8, rel);
    *loc = val;
    break;
  case R_386_PC8:
    checkInt(ctx, loc, val, 8, rel);
    *loc = val;
    break;
  default:
    Err(ctx) << getErrorLoc(ctx, loc) << "unrecognized IA-16 relocation "
             << rel.type;
  }
}

void IA16::relocateAlloc(InputSection &sec, uint8_t *buf) const {
  const uint64_t secAddr = sec.getVA();
  ArrayRef<Relocation> rels = sec.relocs();
  DenseMap<const Symbol *, uint64_t> syntheticAuxBases;
  DenseMap<const Symbol *, uint64_t> syntheticMZAuxOrigins;
  DenseMap<const Symbol *, uint64_t> fixedSelectors;
  DenseMap<const Symbol *, uint64_t> fixedOffsetOrigins;
  DenseSet<std::pair<uint64_t, const Symbol *>> pairedCompanionSelectors;

  bool invalidFixedLayout = false;
  auto fixedLayout = [&](const OutputSection *osec) -> std::optional<FixedSegmentLayout> {
    invalidFixedLayout = false;
    if (!osec)
      return std::nullopt;
    Symbol *selector = ctx.symtab->find(("__ia16_selector_" + osec->name).str());
    Symbol *origin = ctx.symtab->find(("__ia16_offset_origin_" + osec->name).str());
    if (!selector && !origin)
      return std::nullopt;
    auto absolute = [](Symbol *sym) {
      return sym && sym->isDefined() && !cast<Defined>(sym)->section;
    };
    if (!(osec->flags & SHF_ALLOC) || !absolute(selector) ||
        !absolute(origin) || selector->getVA(ctx) > 0xffff ||
        origin->getVA(ctx) > 0xffff || ctx.arg.oFormatMZ || ctx.arg.oFormatNE) {
      Err(ctx) << "invalid or unsupported fixed IA-16 segment layout for "
               << osec->name;
      invalidFixedLayout = true;
      return std::nullopt;
    }
    return FixedSegmentLayout{selector->getVA(ctx), origin->getVA(ctx)};
  };

  auto validateSegmentBase = [&](uint8_t *loc, const Symbol &sym,
                                 uint64_t base) {
    if ((base & 0xf) == 0)
      return true;
    Err(ctx) << getErrorLoc(ctx, loc) << "IA-16 segment base for " << &sym
             << " is not paragraph aligned: " << base;
    return false;
  };

  auto cacheSyntheticAux = [&](const Relocation &target,
                               const Relocation &aux)
      -> std::optional<uint64_t> {
    if (!aux.sym || !target.sym ||
        !(aux.sym->getName().ends_with("!") ||
          (ctx.arg.oFormatMZ && isMZSectionCompanion(*aux.sym))))
      return std::nullopt;

    if (ctx.arg.oFormatMZ) {
      if (std::optional<uint64_t> origin =
              getMZSegmentOrigin(ctx, *aux.sym, target.sym)) {
        syntheticMZAuxOrigins[aux.sym] = *origin;
        // The near base for this MZ companion is zero: the target's VMA is
        // already its segment-relative offset. Cache the physical origin
        // separately for the SEG16 relocation that follows.
        return 0;
      }
    }

    if (!isUndefinedSegmentAux(aux.type, *aux.sym))
      return std::nullopt;

    std::optional<uint64_t> base = getSyntheticSegmentBase(*target.sym);
    if (base)
      syntheticAuxBases.try_emplace(aux.sym, *base);
    return base;
  };

  auto resolveMZAuxOrigin = [&](const Relocation &rel)
      -> std::optional<uint64_t> {
    if (!ctx.arg.oFormatMZ || !rel.sym)
      return std::nullopt;
    if (auto it = syntheticMZAuxOrigins.find(rel.sym);
        it != syntheticMZAuxOrigins.end()) {
      uint64_t origin = it->second;
      // A paired selector consumes this association. Another primary may
      // share its canonical companion spelling (foo and foo$), so a later
      // unpaired selector must derive its own origin rather than reuse it.
      if (rel.type == R_386_SEG16 || rel.type == R_386_SEGRELATIVE)
        syntheticMZAuxOrigins.erase(it);
      return origin;
    }
    return getMZSegmentOrigin(ctx, *rel.sym, nullptr);
  };

  auto resolveUndefinedAuxBase =
      [&](const Relocation &rel) -> std::optional<uint64_t> {
    if (!rel.sym || !isUndefinedSegmentAux(rel.type, *rel.sym))
      return std::nullopt;

    if (auto it = syntheticAuxBases.find(rel.sym);
        it != syntheticAuxBases.end())
      return it->second;

    // MZ section companions need the paired target symbol (handled above) or
    // a globally resolvable base name. Never bind a local `foo!` by spelling
    // through the global table.
    if (ctx.arg.oFormatMZ && rel.sym->isLocal())
      return std::nullopt;

    StringRef name = rel.sym->getName();
    Symbol *baseSym = ctx.symtab->find(name.drop_back());
    if (!baseSym)
      return std::nullopt;

    std::optional<uint64_t> base = getSyntheticSegmentBase(*baseSym);
    if (base)
      syntheticAuxBases.try_emplace(rel.sym, *base);
    return base;
  };

  for (size_t i = 0; i < rels.size(); ++i) {
    const Relocation &rel = rels[i];
    if (rel.expr == R_RELAX_HINT)
      continue;

    // SUB16 can be consumed with a preceding R_386_16 below, so validate
    // that companion here as well as standalone segment relocations.
    const Relocation *aux = &rel;
    bool pairedSub = rel.type == R_386_16 && i + 1 < rels.size() &&
                     rels[i + 1].type == R_386_SUB16 &&
                     rels[i + 1].offset == rel.offset;
    if (pairedSub)
      aux = &rels[i + 1];
    if (pairedSub && aux->sym &&
        isSectionBackedSegelfCompanion(*aux->sym) &&
        rel.offset <= std::numeric_limits<uint64_t>::max() - 2)
      pairedCompanionSelectors.insert({rel.offset + 2, aux->sym});
    bool ambiguousGCAssociation = false;
    if (!pairedSub && ctx.arg.gcSections && aux->sym &&
        isSectionBackedSegelfCompanion(*aux->sym) &&
        !pairedCompanionSelectors.erase({rel.offset, aux->sym})) {
      const auto *defined = cast<Defined>(aux->sym);
      ambiguousGCAssociation =
          getIA16SegelfPrimarySections(*defined->section).empty() &&
          getIA16SegelfPrimaryCandidates(*defined->section).size() > 1;
    }
    if ((aux->type == R_386_SUB16 || aux->type == R_386_SUB32 ||
         aux->type == R_386_SEG16 || aux->type == R_386_SEGRELATIVE) &&
        aux->sym && (hasAmbiguousFixedCompanion(ctx, *aux->sym) ||
                     ambiguousGCAssociation)) {
      Err(ctx) << getErrorLoc(ctx, buf + aux->offset)
               << (ambiguousGCAssociation
                       ? "ambiguous IA-16 companion association with "
                         "--gc-sections: "
                       : "ambiguous IA-16 companion with fixed segment "
                         "layout: ")
               << aux->sym;
      if (pairedSub)
        ++i;
      continue;
    }

    // The NE loader writes selectors; a flat ELF paragraph is never a
    // Windows selector. The NE writer validates and records these sites.
    if (ctx.arg.oFormatNE &&
        (rel.type == R_386_SEG16 || rel.type == R_386_SEGRELATIVE)) {
      if (rel.sym && isMZSegmentCompanion(*rel.sym))
        (void)fixedLayout(getCompanionPrimary(ctx, *rel.sym));
      continue;
    }

    if (ctx.arg.oFormatNE && rel.type == R_386_16 && rel.sym &&
        rel.sym->isDefined() && i + 2 < rels.size() &&
        rels[i + 1].type == R_386_SUB16 && rels[i + 1].offset == rel.offset &&
        rels[i + 1].sym &&
        rels[i + 1].sym->getName() == (rel.sym->getName() + "!").str() &&
        rels[i + 2].type == R_386_SEG16 &&
        rels[i + 2].offset == rel.offset + 2 && rels[i + 2].sym &&
        isIA16SegelfSelectorFor(*rel.sym, *rels[i + 1].sym, *rels[i + 2].sym)) {
      i += 2;
      continue;
    }

    if (ctx.arg.oFormatNE && rel.sym && rel.sym->isUndefined()) {
      StringRef name = rel.sym->getName();
      if (name.ends_with("!"))
        name = name.drop_back();
      if (ctx.arg.neImports.contains(name))
        continue;
    }

    uint8_t *loc = buf + rel.offset;
    const uint64_t p = secAddr + rel.offset;

    // GNU BFD processes IA-16 REL relocations in order. The only overflow
    // exception is R_386_16 followed immediately by a same-offset
    // R_386_SUB16: write the intermediate low 16 bits, then subtract.
    if (rel.type == R_386_16 && i + 1 < rels.size()) {
      const Relocation &sub = rels[i + 1];
      if (sub.offset == rel.offset && sub.type == R_386_SUB16) {
        if (rel.sym && sub.sym && isMZSegmentCompanion(*sub.sym)) {
          std::optional<FixedSegmentLayout> layout =
              fixedLayout(rel.sym->getOutputSection());
          if (invalidFixedLayout) {
            ++i;
            continue;
          }
          if (layout) {
            uint64_t target = sec.getRelocTargetVA(ctx, rel, p);
            if (target < layout->offsetOrigin ||
                target - layout->offsetOrigin > 0xffff || sub.addend != 0) {
              Err(ctx) << getErrorLoc(ctx, loc)
                       << "IA-16 offset outside selected segment";
              ++i;
              continue;
            }
            relocate(loc, rel, target - layout->offsetOrigin);
            fixedSelectors[sub.sym] = layout->selector;
            ++i;
            continue;
          }
        }
        // NE selectors have independent offset spaces. Normalize a GNU
        // symbol/symbol! pair to its code or automatic-data segment.
        if (ctx.arg.oFormatNE && rel.sym && rel.sym->isDefined() && sub.sym &&
            sub.addend == 0 &&
            sub.sym->getName() == (rel.sym->getName() + "!").str()) {
          if (OutputSection *target = rel.sym->getOutputSection()) {
            uint64_t base = target->addr;
            uint64_t prefix = 0;
            if (!(target->flags & SHF_EXECINSTR)) {
              prefix = IA16NEInstanceSize;
              for (OutputSection *candidate : ctx.outputSections)
                if ((candidate->flags & SHF_ALLOC) &&
                    !(candidate->flags & SHF_EXECINSTR) && candidate->size)
                  base = std::min(base, candidate->addr);
            }
            relocate(loc, rel,
                     sec.getRelocTargetVA(ctx, rel, p) - base + prefix);
            ++i;
            continue;
          }
        }
        const uint64_t val =
            SignExtend64(sec.getRelocTargetVA(ctx, rel, p), 32);

        uint64_t subVal;
        if (sub.sym &&
            (isUndefinedSegmentAux(sub.type, *sub.sym) ||
             (ctx.arg.oFormatMZ && isMZSegmentCompanion(*sub.sym)))) {
          std::optional<uint64_t> synthetic =
              cacheSyntheticAux(rel, sub);
          if (!synthetic) {
            if (isUndefinedSegmentAux(sub.type, *sub.sym)) {
              Err(ctx) << getErrorLoc(ctx, loc)
                       << "cannot derive IA-16 segment base for " << sub.sym;
              ++i;
              continue;
            }
            write16le(loc, val);
            subVal = SignExtend64(sec.getRelocTargetVA(ctx, sub, p), 32);
          } else {
            if (!validateSegmentBase(loc, *sub.sym, *synthetic)) {
              ++i;
              continue;
            }
            if (ctx.arg.oFormatMZ &&
                syntheticMZAuxOrigins.contains(sub.sym))
              relocate(loc, rel, val);
            else
              write16le(loc, val);
            subVal = *synthetic + sub.addend;
          }
        } else {
          write16le(loc, val);
          subVal =
              SignExtend64(sec.getRelocTargetVA(ctx, sub, p), 32);
        }
        relocate(loc, sub, subVal);
        ++i;
        continue;
      }
    }

    // R_386_32 does not need deferred overflow checking, but pre-cache the
    // matching undefined auxiliary so the following subtraction and SEG16
    // retain the target section's paragraph base even for local symbols.
    if (rel.type == R_386_32 && i + 1 < rels.size()) {
      const Relocation &sub = rels[i + 1];
      if (sub.offset == rel.offset && sub.type == R_386_SUB32) {
        if (rel.sym && sub.sym && isMZSegmentCompanion(*sub.sym)) {
          std::optional<FixedSegmentLayout> layout =
              fixedLayout(rel.sym->getOutputSection());
          if (invalidFixedLayout) {
            ++i;
            continue;
          }
          if (layout) {
            uint64_t target = sec.getRelocTargetVA(ctx, rel, p);
            if (target < layout->offsetOrigin ||
                target - layout->offsetOrigin > 0xffff || sub.addend != 0) {
              Err(ctx) << getErrorLoc(ctx, loc)
                       << "IA-16 offset outside selected segment";
              ++i;
              continue;
            }
            fixedOffsetOrigins[sub.sym] = layout->offsetOrigin;
            fixedSelectors[sub.sym] = layout->selector;
          }
        }
        (void)cacheSyntheticAux(rel, sub);
      }
    }

    if (rel.type == R_386_SUB32 && rel.sym) {
      if (auto it = fixedOffsetOrigins.find(rel.sym);
          it != fixedOffsetOrigins.end()) {
        relocate(loc, rel, it->second);
        fixedOffsetOrigins.erase(it);
        continue;
      }
    }

    if ((rel.type == R_386_SUB16 || rel.type == R_386_SUB32) && rel.sym &&
        isMZSegmentCompanion(*rel.sym)) {
      std::optional<FixedSegmentLayout> layout =
          fixedLayout(getCompanionPrimary(ctx, *rel.sym));
      if (invalidFixedLayout)
        continue;
      if (layout) {
        relocate(loc, rel, layout->offsetOrigin + rel.addend);
        continue;
      }
    }

    if (rel.sym && (rel.type == R_386_SUB16 || rel.type == R_386_SUB32) &&
        resolveMZAuxOrigin(rel)) {
      // MZ VAs are already offsets within their segment. A section-associated
      // companion therefore contributes no subtraction to the near address.
      relocate(loc, rel, rel.addend);
      continue;
    }

    if (ctx.arg.oFormatMZ && rel.sym &&
        (rel.type == R_386_SUB16 || rel.type == R_386_SUB32) &&
        isMZSegmentCompanion(*rel.sym) && rel.sym->isDefined() &&
        (isMZSectionCompanion(*rel.sym) || rel.sym->getOutputSection())) {
      Err(ctx) << getErrorLoc(ctx, loc)
               << "cannot derive MZ segment origin for IA-16 companion "
               << rel.sym;
      continue;
    }

    if ((rel.type == R_386_SEG16 || rel.type == R_386_SEGRELATIVE) &&
        rel.sym) {
      std::optional<uint64_t> fixedSelector;
      if (auto it = fixedSelectors.find(rel.sym); it != fixedSelectors.end()) {
        fixedSelector = it->second;
        fixedSelectors.erase(it);
      } else if (isMZSegmentCompanion(*rel.sym)) {
        if (std::optional<FixedSegmentLayout> layout =
                fixedLayout(getCompanionPrimary(ctx, *rel.sym)))
          fixedSelector = layout->selector;
        if (invalidFixedLayout)
          continue;
      }
      if (fixedSelector) {
        if (rel.addend != 0) {
          Err(ctx) << getErrorLoc(ctx, loc)
                   << "addend on fixed IA-16 segment selector";
          continue;
        }
        relocate(loc, rel, *fixedSelector << 4);
        continue;
      }
      if (std::optional<uint64_t> origin = resolveMZAuxOrigin(rel)) {
        if (!validateSegmentBase(loc, *rel.sym, *origin))
          continue;
        relocate(loc, rel, *origin + rel.addend);
        continue;
      }
      if (ctx.arg.oFormatMZ && isMZSegmentCompanion(*rel.sym) &&
          rel.sym->isDefined() &&
          (isMZSectionCompanion(*rel.sym) || rel.sym->getOutputSection())) {
        Err(ctx) << getErrorLoc(ctx, loc)
                 << "cannot derive MZ segment origin for IA-16 companion "
                 << rel.sym;
        continue;
      }
    }

    if (rel.sym && isUndefinedSegmentAux(rel.type, *rel.sym)) {
      std::optional<uint64_t> base = resolveUndefinedAuxBase(rel);
      if (!base) {
        Err(ctx) << getErrorLoc(ctx, loc)
                 << "cannot resolve GNU IA-16 auxiliary symbol " << rel.sym;
        continue;
      }
      if (!validateSegmentBase(loc, *rel.sym, *base))
        continue;
      relocate(loc, rel, *base + rel.addend);
      continue;
    }

    if (rel.type == R_386_16 && rel.sym && rel.sym->isDefined()) {
      std::optional<FixedSegmentLayout> layout =
          fixedLayout(rel.sym->getOutputSection());
      if (invalidFixedLayout)
        continue;
      if (layout) {
        uint64_t target = sec.getRelocTargetVA(ctx, rel, p);
        if (target < layout->offsetOrigin ||
            target - layout->offsetOrigin > 0xffff) {
          Err(ctx) << getErrorLoc(ctx, loc)
                   << "IA-16 offset outside selected segment";
          continue;
        }
        relocate(loc, rel, target - layout->offsetOrigin);
        continue;
      }
    }

    // This opt-in relocation marks an 8086 near jump or near call to a
    // shared code sequence.
    // Unlike ordinary PC16, it must fail closed unless final layout proves
    // both ends belong to the same executable output section and code segment.
    if (rel.type == R_386_IA16_PCREL16_CHECKED) {
      OutputSection *osec = sec.getOutputSection();
      const auto *defined = dyn_cast_or_null<Defined>(rel.sym);
      if (!defined || !defined->section || !osec ||
          !(sec.flags & SHF_EXECINSTR) ||
          !(defined->section->flags & SHF_EXECINSTR) ||
          rel.sym->getOutputSection() != osec || !(osec->flags & SHF_ALLOC) ||
          !(osec->flags & SHF_EXECINSTR)) {
        Err(ctx) << getErrorLoc(ctx, loc)
                 << "checked IA-16 near relocation crosses output sections";
        continue;
      }
      if (rel.offset == 0 || sec.content().size() < 2 ||
          rel.offset > sec.content().size() - 2 ||
          (sec.content()[rel.offset - 1] != 0xe9 &&
           sec.content()[rel.offset - 1] != 0xe8) || rel.addend != -2) {
        Err(ctx) << getErrorLoc(ctx, loc)
                 << "invalid checked IA-16 near jump encoding";
        continue;
      }
      // IA-16 REL chains can otherwise overwrite the validated opcode or
      // displacement after this relocation has been applied.
      bool overlaps = false;
      const uint64_t instructionStart = rel.offset - 1;
      for (const Relocation &other : rels) {
        if (&other == &rel || other.expr == R_RELAX_HINT)
          continue;
        unsigned width;
        switch (other.type) {
        case R_386_8:
        case R_386_PC8:
          width = 1;
          break;
        case R_386_16:
        case R_386_PC16:
        case R_386_IA16_PCREL16_CHECKED:
        case R_386_SUB16:
        case R_386_SEG16:
        case R_386_SEGRELATIVE:
          width = 2;
          break;
        default:
          // Other supported IA-16 relocations write at most four bytes.
          width = 4;
          break;
        }
        if (other.offset <= rel.offset + 1 &&
            (other.offset >= instructionStart ||
             width > instructionStart - other.offset)) {
          overlaps = true;
          break;
        }
      }
      if (overlaps) {
        Err(ctx) << getErrorLoc(ctx, loc)
                 << "overlapping relocation at checked IA-16 near jump";
        continue;
      }
      uint64_t base = osec->addr;
      std::optional<FixedSegmentLayout> layout;
      if (ctx.arg.oFormatMZ)
        base = 0;
      else if ((layout = fixedLayout(osec)))
        base = layout->offsetOrigin;
      if (invalidFixedLayout)
        continue;
      // A flat binary has no file header to identify its runtime segment
      // origin. An explicit fixed-layout pair makes that origin part of the
      // script contract. Without one, infer it from the executable section's
      // own VMA only when the section begins on a paragraph boundary and its
      // load address is the same; otherwise the linker cannot prove that the
      // bytes will execute at the inferred origin.
      if (ctx.arg.oFormatBinary && !layout &&
          (osec->getLMA() != osec->addr || (osec->addr & 15))) {
        Err(ctx) << getErrorLoc(ctx, loc)
                 << "checked IA-16 binary near relocation requires fixed "
                    "segment metadata for an unaligned or load-addressed code section";
        continue;
      }
      uint64_t target = rel.sym->getVA(ctx);
      bool invalidMZOrigin =
          ctx.arg.oFormatMZ &&
          (osec->getLMA() < osec->addr || ((osec->getLMA() - osec->addr) & 15));
      if ((base & 15) || invalidMZOrigin ||
          osec->addr > std::numeric_limits<uint64_t>::max() - osec->size ||
          p > std::numeric_limits<uint64_t>::max() - 2 || osec->addr < base ||
          osec->addr - base > 65536 ||
          osec->size > 65536 - (osec->addr - base) || p < osec->addr ||
          osec->size < 2 || p - osec->addr > osec->size - 2 ||
          target < osec->addr || target - osec->addr >= osec->size) {
        Err(ctx) << getErrorLoc(ctx, loc)
                 << "checked IA-16 near relocation exceeds one code segment";
        continue;
      }
      // 16-bit IP wraps within a segment, including beyond signed rel16.
      write16le(loc, target - (p + 2));
      continue;
    }

    if ((rel.type == R_386_PC16 || rel.type == R_386_PC8) && rel.sym &&
        rel.sym->isDefined() && sec.getOutputSection() &&
        (sec.getOutputSection()->flags & SHF_EXECINSTR) &&
        rel.sym->getOutputSection() &&
        (rel.sym->getOutputSection()->flags & SHF_EXECINSTR)) {
      std::optional<FixedSegmentLayout> target =
          fixedLayout(rel.sym->getOutputSection());
      if (invalidFixedLayout)
        continue;
      std::optional<FixedSegmentLayout> source = fixedLayout(sec.getOutputSection());
      if (invalidFixedLayout)
        continue;
      if (target || source) {
        if (!target || !source || target->selector != source->selector) {
          Err(ctx) << getErrorLoc(ctx, loc)
                   << "near IA-16 relocation crosses code selectors";
          continue;
        }
        uint64_t value = sec.getRelocTargetVA(ctx, rel, p);
        relocate(loc, rel, value + source->offsetOrigin - target->offsetOrigin);
        continue;
      }
    }

    uint64_t val = SignExtend64(sec.getRelocTargetVA(ctx, rel, p), 32);
    if (ctx.arg.oFormatNE && rel.type == R_386_16 && rel.sym) {
      OutputSection *target = rel.sym->getOutputSection();
      if (target && (target->flags & SHF_ALLOC) &&
          (target->flags & SHF_EXECINSTR)) {
        val -= target->addr;
      } else if (target && (target->flags & SHF_ALLOC)) {
        uint64_t base = UINT64_MAX;
        for (OutputSection *candidate : ctx.outputSections)
          if ((candidate->flags & SHF_ALLOC) &&
              !(candidate->flags & SHF_EXECINSTR) && candidate->size)
            base = std::min(base, candidate->addr);
        if (base != UINT64_MAX)
          val = val - base + IA16NEInstanceSize;
      }
    }
    if (rel.type == R_386_PC16 && rel.sym) {
      OutputSection *osec = sec.getOutputSection();
      if (ctx.arg.oFormatNE && osec &&
          osec == rel.sym->getOutputSection() && osec->size <= 65536) {
        uint64_t destination = p + 2 + val;
        if (destination >= osec->addr && destination - osec->addr < 65536) {
          write16le(loc, val);
          continue;
        }
      }
      uint64_t segmentBase = osec ? osec->addr : 0;
      if (osec && (segmentBase & 0xf)) {
        // A ROM's executable section can start after a header. In that case,
        // use the earliest allocated VMA section as the image origin, but
        // only when it provides a paragraph-aligned base.
        OutputSection *imageOrigin = nullptr;
        for (OutputSection *candidate : ctx.outputSections)
          if ((candidate->flags & SHF_ALLOC) &&
              candidate->addr <= osec->addr &&
              (!imageOrigin || candidate->addr < imageOrigin->addr))
            imageOrigin = candidate;
        if (imageOrigin)
          segmentBase = imageOrigin->addr;
      }
      // A near call/jump updates a 16-bit IP, so rel16 may wrap across the
      // signed 32 KiB boundary within one code segment. Admit that only when
      // the complete output section and both endpoints prove the same
      // paragraph-aligned 64 KiB segment; otherwise keep the overflow check.
      // The PC-relative field's implicit addend includes its two-byte width.
      const uint64_t nextPC = p + 2;
      const uint64_t destination = nextPC + val;
      const uint64_t sectionOffset = osec && osec->addr >= segmentBase
                                         ? osec->addr - segmentBase
                                         : 0x10001;
      if (osec && osec == rel.sym->getOutputSection() &&
          (osec->flags & SHF_EXECINSTR) && (segmentBase & 0xf) == 0 &&
          sectionOffset <= 0x10000 &&
          osec->size <= 0x10000 - sectionOffset &&
          nextPC >= osec->addr &&
          nextPC - osec->addr <= 0x10000 && destination >= osec->addr &&
          destination - osec->addr < 0x10000 &&
          nextPC >= segmentBase && nextPC - segmentBase <= 0x10000 &&
          destination >= segmentBase &&
          destination - segmentBase < 0x10000) {
        write16le(loc, val);
        continue;
      }
    }
    relocate(loc, rel, val);
  }
}

void elf::setIA16TargetInfo(Ctx &ctx) {
  assert(ctx.arg.isIA16 && ctx.arg.emachine == EM_386 &&
         "IA-16 link mode must retain the GNU EM_386 identity");
  ctx.target.reset(new IA16(ctx));
}
