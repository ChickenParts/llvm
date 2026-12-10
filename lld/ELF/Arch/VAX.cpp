//===- VAX.cpp ------------------------------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
// LLD ELF backend for VAX (static, little-endian). Supports the static
// relocations emitted by the native backend and GNU as:
//   R_VAX_32/16/8 (absolute), R_VAX_PC32/PC16/PC8 (PC-relative, relative to
//   the end of the patched field per binutils semantics), plus the static-link
//   form of R_VAX_GOT32. Dynamic GOT/PLT relocations are not supported.
//===----------------------------------------------------------------------===//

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
class VAX final : public TargetInfo {
public:
  VAX(Ctx &);
  RelExpr getRelExpr(RelType type, const Symbol &s,
                     const uint8_t *loc) const override;
  void relocate(uint8_t *loc, const Relocation &rel,
                uint64_t val) const override;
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

  if (ctx.arg.shared || ctx.arg.pie)
    Err(ctx) << "VAX ELF shared objects and PIE are not supported";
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
  case R_VAX_PC32:
  case R_VAX_PC16:
  case R_VAX_PC8:
    return R_PC;
  case R_VAX_GOT32:
    // A static link can use the PC-relative form when the symbol is local to
    // the final image. A shared symbol needs the dynamic GOT semantics (and
    // the 0xef -> 0xff indirect-operand relaxation), which are unsupported.
    if (s.isShared()) {
      Err(ctx) << getErrorLoc(ctx, loc)
               << "unsupported VAX R_VAX_GOT32 relocation against shared symbol "
               << &s;
      return R_NONE;
    }
    return R_PC;
  default:
    Err(ctx) << getErrorLoc(ctx, loc) << "unsupported VAX relocation "
             << type;
    return R_NONE;
  }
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
  case R_VAX_PC32:
  case R_VAX_GOT32:
    // Both static relocations encode a full-width displacement from the end of
    // the field. For R_VAX_GOT32 the original 0xef operand is already the
    // direct form; dynamic GOT links would also set its indirect bit, which
    // this backend rejects above. The displacement wraps in the 32-bit address
    // space, as GNU ld does.
    val -= 4;
    write32le(loc, val);
    return;
  default:
    Err(ctx) << getErrorLoc(ctx, loc) << "unsupported VAX relocation "
             << rel.type;
  }
}

void elf::setVAXTargetInfo(Ctx &ctx) { ctx.target.reset(new VAX(ctx)); }
