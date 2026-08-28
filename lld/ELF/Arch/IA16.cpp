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

#include "Symbols.h"
#include "Target.h"
#include "llvm/BinaryFormat/ELF.h"
#include "llvm/Support/Endian.h"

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

RelExpr IA16::getRelExpr(RelType type, const Symbol &s,
                         const uint8_t *loc) const {
  switch (type) {
  case R_386_32:
  case R_386_16:
  case R_386_SUB16:
  case R_386_SUB32:
  case R_386_SEG16:
  case R_386_SEGRELATIVE:
  case R_386_8:
    return R_ABS;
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

  for (size_t i = 0; i < rels.size(); ++i) {
    const Relocation &rel = rels[i];
    uint8_t *loc = buf + rel.offset;

    if (rel.type == R_386_SUB16 || rel.type == R_386_SUB32) {
      Err(ctx) << getErrorLoc(ctx, loc) << rel.type
               << " must immediately follow a same-offset "
               << (rel.type == R_386_SUB16 ? "R_386_16" : "R_386_32")
               << " relocation";
      continue;
    }

    if (i + 1 < rels.size()) {
      const Relocation &sub = rels[i + 1];
      const bool isPair =
          sub.offset == rel.offset &&
          ((rel.type == R_386_16 && sub.type == R_386_SUB16) ||
           (rel.type == R_386_32 && sub.type == R_386_SUB32));
      if (isPair) {
        const uint64_t p = secAddr + rel.offset;
        const uint64_t val =
            sec.getRelocTargetVA(ctx, rel, p) -
            sec.getRelocTargetVA(ctx, sub, p);
        relocate(loc, rel, SignExtend64(val, 32));
        ++i;
        continue;
      }
    }

    const uint64_t val = SignExtend64(
        sec.getRelocTargetVA(ctx, rel, secAddr + rel.offset), 32);
    relocate(loc, rel, val);
  }
}

void elf::setIA16TargetInfo(Ctx &ctx) {
  ctx.target.reset(new IA16(ctx));
  // `elf_ia16` is an internal emulation selector. GNU IA-16 objects and output
  // files use the standard EM_386 identity, so normalize the public identity
  // after target selection and before input compatibility checks/output.
  ctx.arg.emachine = EM_386;
}
