//===- IA16.cpp -----------------------------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// IA-16 is a 16-bit x86 target (8086/80186/80286). This provides minimal
// linker support for linking IA-16 ELF objects into flat binaries (e.g. .COM
// files for DOS). No dynamic linking, GOT, PLT, or TLS support is needed.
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
};
} // namespace

IA16::IA16(Ctx &ctx) : TargetInfo(ctx) {
  // INT3 (0xCC) as trap instruction, repeated to fill 4 bytes
  trapInstr = {0xcc, 0xcc, 0xcc, 0xcc};
  // No dynamic linking support for IA-16
  symbolicRel = R_IA16_16;
  // DOS has no virtual memory / paging.  Pack sections contiguously with
  // no page-alignment gaps.
  defaultMaxPageSize = 1;
  defaultCommonPageSize = 1;
  // Image base 0 for DOS (MZ header sits before the load image; the
  // loader places the image right after the header at segment:0000).
  defaultImageBase = 0;
}

RelExpr IA16::getRelExpr(RelType type, const Symbol &s,
                         const uint8_t *loc) const {
  switch (type) {
  case R_IA16_32:
  case R_IA16_16:
  case R_IA16_OFF16:
  case R_IA16_SEG16:
  case R_IA16_SEGRELATIVE:
  case R_IA16_8:
    return R_ABS;
  case R_IA16_PC32:
  case R_IA16_PC16:
  case R_IA16_PC8:
    return R_PC;
  default:
    Err(ctx) << getErrorLoc(ctx, loc) << "unknown relocation (" << type
             << ") against symbol " << &s;
    return R_NONE;
  }
}

int64_t IA16::getImplicitAddend(const uint8_t *buf, RelType type) const {
  switch (type) {
  case R_IA16_32:
  case R_IA16_PC32:
    return SignExtend64<32>(read32le(buf));
  case R_IA16_16:
  case R_IA16_OFF16:
  case R_IA16_PC16:
  case R_IA16_SEG16:
  case R_IA16_SEGRELATIVE:
    return SignExtend64<16>(read16le(buf));
  case R_IA16_8:
  case R_IA16_PC8:
    return SignExtend64<8>(*buf);
  default:
    return 0;
  }
}

void IA16::relocate(uint8_t *loc, const Relocation &rel, uint64_t val) const {
  switch (rel.type) {
  case R_IA16_32:
  case R_IA16_PC32:
    checkIntUInt(ctx, loc, val, 32, rel);
    write32le(loc, val);
    break;
  case R_IA16_16:
  case R_IA16_OFF16:
  case R_IA16_PC16:
    checkIntUInt(ctx, loc, val, 16, rel);
    write16le(loc, val);
    break;
  case R_IA16_SEG16:
    // Segment relocation: value is a 16-bit segment selector
    checkIntUInt(ctx, loc, val, 16, rel);
    write16le(loc, val);
    break;
  case R_IA16_SEGRELATIVE:
    // Offset relative to segment base (16-bit)
    checkIntUInt(ctx, loc, val, 16, rel);
    write16le(loc, val);
    break;
  case R_IA16_8:
  case R_IA16_PC8:
    checkIntUInt(ctx, loc, val, 8, rel);
    *loc = val;
    break;
  default:
    Err(ctx) << getErrorLoc(ctx, loc) << "unrecognized relocation " << rel.type;
  }
}

void elf::setIA16TargetInfo(Ctx &ctx) { ctx.target.reset(new IA16(ctx)); }
