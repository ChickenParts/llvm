#!/usr/bin/env python3
'''Apply the first IA-16 completion tranche.

This script is intentionally deterministic and idempotent.  It fixes target
register-class selection, wires the IA-16 builtins into compiler-rt, replaces
pathological/corrupting arithmetic helpers, makes segmented ELF relocations
explicit, and hardens the legacy image/OMF writers against silent truncation
and undefined memory access.
'''

from __future__ import annotations

import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def load(path: str) -> str:
    return (ROOT / path).read_text(encoding="utf-8")


def save(path: str, text: str) -> None:
    p = ROOT / path
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(text, encoding="utf-8")


def replace_once(path: str, old: str, new: str) -> None:
    text = load(path)
    if new in text:
        return
    count = text.count(old)
    if count != 1:
        raise RuntimeError(f"{path}: expected one exact match, found {count}")
    save(path, text.replace(old, new, 1))


def regex_once(path: str, pattern: str, repl: str, flags: int = 0) -> None:
    text = load(path)
    new_text, count = re.subn(pattern, repl, text, count=1, flags=flags)
    if count == 0:
        # Treat an already-applied replacement as idempotent when the complete
        # replacement body is present.
        if repl.strip() in text:
            return
        raise RuntimeError(f"{path}: regex did not match: {pattern[:120]!r}")
    save(path, new_text)


# ---------------------------------------------------------------------------
# compiler-rt build integration
# ---------------------------------------------------------------------------

replace_once(
    "compiler-rt/cmake/builtin-config-ix.cmake",
    "set(X86 i386)\nset(X86_64 x86_64)\n",
    "set(X86 i386)\nset(X86_64 x86_64)\nset(IA16 ia16)\n",
)

replace_once(
    "compiler-rt/cmake/builtin-config-ix.cmake",
    "set(ALL_BUILTIN_SUPPORTED_ARCH\n  ${X86} ${X86_64} ${AMDGPU} ${ARM32} ${ARM64} ${AVR}\n",
    "set(ALL_BUILTIN_SUPPORTED_ARCH\n  ${IA16} ${X86} ${X86_64} ${AMDGPU} ${ARM32} ${ARM64} ${AVR}\n",
)

replace_once(
    "compiler-rt/cmake/base-config-ix.cmake",
    '''    elseif("${COMPILER_RT_DEFAULT_TARGET_ARCH}" MATCHES "i[2-6]86|x86|amd64")
      if(NOT MSVC)
''',
    '''    elseif("${COMPILER_RT_DEFAULT_TARGET_ARCH}" MATCHES "ia16")
      test_target_arch(ia16 "__IA16__"
                       "--target=ia16-unknown-elf" "-mcpu=8086")
    elseif("${COMPILER_RT_DEFAULT_TARGET_ARCH}" MATCHES "i[2-6]86|x86|amd64")
      if(NOT MSVC)
''',
)

ia16_sources = '''# 16-bit x86 / IA-16.  Keep architecture-specific integer helpers ahead of
# GENERIC_SOURCES; filter_builtin_sources() removes generic files with matching
# basenames while retaining the generic floating-point and utility routines.
set(ia16_SOURCES
  ia16/ashldi3.S
  ia16/ashlsi3.S
  ia16/ashrdi3.S
  ia16/ashrsi3.S
  ia16/divdi3.S
  ia16/divsi3.S
  ia16/far_memcpy.S
  ia16/lshrdi3.S
  ia16/lshrsi3.S
  ia16/moddi3.S
  ia16/modsi3.S
  ia16/muldi3.S
  ia16/mulsi3.S
  ia16/udivdi3.S
  ia16/udivsi3.S
  ia16/umoddi3.S
  ia16/umodsi3.S
  ${GENERIC_SOURCES}
)

'''
text = load("compiler-rt/lib/builtins/CMakeLists.txt")
if "set(ia16_SOURCES" not in text:
    marker = "# 8-bit AVR MCU\n"
    if marker not in text:
        raise RuntimeError("compiler-rt CMakeLists: AVR marker not found")
    save("compiler-rt/lib/builtins/CMakeLists.txt",
         text.replace(marker, ia16_sources + marker, 1))

# ---------------------------------------------------------------------------
# Correct, bounded IA-16 integer runtime helpers.
# ---------------------------------------------------------------------------

save(
    "compiler-rt/lib/builtins/ia16/udivsi3.S",
    r'''// __udivsi3: 32-bit unsigned divide for IA-16
// Arguments: [BP+4]=dividend_lo, [BP+6]=dividend_hi,
//            [BP+8]=divisor_lo,  [BP+10]=divisor_hi
// Result: DX:AX = dividend / divisor
//
// Restoring binary long division.  The previous repeated-subtraction
// implementation took up to 2^32 iterations (for UINT32_MAX / 1), which made
// ordinary generated code effectively hang on an 8086.
    .code16
    .text
    .globl __udivsi3
__udivsi3:
    pushw   %bp
    movw    %sp, %bp
    pushw   %bx
    pushw   %si
    pushw   %di

    // Preserve the dividend in the quotient shift register DX:AX.
    movw    4(%bp), %ax
    movw    6(%bp), %dx
    xorw    %si, %si        // remainder low
    xorw    %di, %di        // remainder high

    // Match compiler-rt's established non-trapping fallback for this target:
    // a zero divisor returns zero rather than executing DIV and trapping.
    movw    8(%bp), %bx
    orw     10(%bp), %bx
    jz      .Ludivsi_zero

    movw    $32, %cx
.Ludivsi_loop:
    // Shift the next dividend bit into DI:SI while building the quotient
    // in-place in DX:AX.
    shlw    $1, %ax
    rclw    $1, %dx
    rclw    $1, %si
    rclw    $1, %di

    // if (remainder >= divisor) { remainder -= divisor; quotient |= 1; }
    cmpw    10(%bp), %di
    ja      .Ludivsi_sub
    jb      .Ludivsi_next
    cmpw    8(%bp), %si
    jb      .Ludivsi_next

.Ludivsi_sub:
    subw    8(%bp), %si
    sbbw    10(%bp), %di
    orw     $1, %ax

.Ludivsi_next:
    decw    %cx
    jnz     .Ludivsi_loop
    jmp     .Ludivsi_done

.Ludivsi_zero:
    xorw    %ax, %ax
    xorw    %dx, %dx

.Ludivsi_done:
    popw    %di
    popw    %si
    popw    %bx
    popw    %bp
    retw
''',
)

save(
    "compiler-rt/lib/builtins/ia16/umodsi3.S",
    r'''// __umodsi3: 32-bit unsigned modulo for IA-16
// Arguments: [BP+4]=dividend_lo, [BP+6]=dividend_hi,
//            [BP+8]=divisor_lo,  [BP+10]=divisor_hi
// Result: DX:AX = dividend % divisor
//
// This shares the bounded 32-step restoring-division scheme used by
// __udivsi3, but returns the remainder directly.  It avoids the former
// divide-then-multiply sequence and preserves all IA-16 callee-saved GPRs.
    .code16
    .text
    .globl __umodsi3
__umodsi3:
    pushw   %bp
    movw    %sp, %bp
    pushw   %bx
    pushw   %si
    pushw   %di

    movw    4(%bp), %ax     // quotient/dividend shift register, low
    movw    6(%bp), %dx     // quotient/dividend shift register, high
    xorw    %si, %si        // remainder low
    xorw    %di, %di        // remainder high

    movw    8(%bp), %bx
    orw     10(%bp), %bx
    jz      .Lumodsi_zero

    movw    $32, %cx
.Lumodsi_loop:
    shlw    $1, %ax
    rclw    $1, %dx
    rclw    $1, %si
    rclw    $1, %di

    cmpw    10(%bp), %di
    ja      .Lumodsi_sub
    jb      .Lumodsi_next
    cmpw    8(%bp), %si
    jb      .Lumodsi_next

.Lumodsi_sub:
    subw    8(%bp), %si
    sbbw    10(%bp), %di

.Lumodsi_next:
    decw    %cx
    jnz     .Lumodsi_loop

    movw    %si, %ax
    movw    %di, %dx
    jmp     .Lumodsi_done

.Lumodsi_zero:
    xorw    %ax, %ax
    xorw    %dx, %dx

.Lumodsi_done:
    popw    %di
    popw    %si
    popw    %bx
    popw    %bp
    retw
''',
)

# __mulsi3 uses BX as an accumulator; BX is callee-saved in every supported
# IA-16 C ABI and is not part of a 32-bit return value.
replace_once(
    "compiler-rt/lib/builtins/ia16/mulsi3.S",
    "    movw    %sp, %bp\n    pushw   %si\n",
    "    movw    %sp, %bp\n    pushw   %bx\n    pushw   %si\n",
)
replace_once(
    "compiler-rt/lib/builtins/ia16/mulsi3.S",
    "    popw    %si\n    popw    %bp\n",
    "    popw    %si\n    popw    %bx\n    popw    %bp\n",
)

# In the original 64-bit division/modulo helpers, locals at BP-2/BP-4
# overwrote the SI/DI saves. Allocate locals first and place the saves below
# them; the existing local offsets then become valid.
for path, local_size in (
    ("compiler-rt/lib/builtins/ia16/udivdi3.S", 18),
    ("compiler-rt/lib/builtins/ia16/umoddi3.S", 10),
):
    replace_once(
        path,
        f"    movw    %sp, %bp\n    pushw   %si\n    pushw   %di\n"
        f"    subw    ${local_size}, %sp",
        f"    movw    %sp, %bp\n    subw    ${local_size}, %sp\n"
        f"    pushw   %si\n    pushw   %di",
    )
    replace_once(
        path,
        f"    addw    ${local_size}, %sp\n    popw    %di\n    popw    %si\n",
        f"    popw    %di\n    popw    %si\n    addw    ${local_size}, %sp\n",
    )

# ---------------------------------------------------------------------------
# Register-class correctness for a target with no 32-bit physical GPRs.
# ---------------------------------------------------------------------------

replace_once(
    "llvm/lib/Target/X86/X86RegisterInfo.cpp",
    '''X86RegisterInfo::getPointerRegClass(unsigned Kind) const {
  assert(Kind == 0 && "this should only be used for default cases");
  if (IsTarget64BitLP64)
''',
    '''X86RegisterInfo::getPointerRegClass(unsigned Kind) const {
  assert(Kind == 0 && "this should only be used for default cases");
  // IA-16 pointer values are legalized into one or two 16-bit components.
  // Returning GR32 here lets generic code allocate nonexistent 386 registers
  // even when the DataLayout says the pointer itself is 16 bits.
  if (IsIA16)
    return &X86::GR16RegClass;
  if (IsTarget64BitLP64)
''',
)

replace_once(
    "llvm/lib/Target/X86/X86RegisterInfo.cpp",
    '''  if (RC == &X86::CCRRegClass) {
    if (Is64Bit)
      return &X86::GR64RegClass;
    else
      return &X86::GR32RegClass;
  }
''',
    '''  if (RC == &X86::CCRRegClass) {
    if (Is64Bit)
      return &X86::GR64RegClass;
    if (IsIA16)
      return &X86::GR16RegClass;
    return &X86::GR32RegClass;
  }
''',
)

replace_once(
    "llvm/lib/Target/X86/X86RegisterInfo.cpp",
    '''  switch (RC->getID()) {
  default:
    return 0;
  case X86::GR32RegClassID:
''',
    '''  switch (RC->getID()) {
  default:
    return 0;
  case X86::GR16RegClassID:
    // Eight architectural 16-bit GPRs minus SP and the always-reserved BP.
    // Keep one unit of headroom for fixed-register constraints.
    return IsIA16 ? 5 : 0;
  case X86::GR32RegClassID:
''',
)

replace_once(
    "llvm/lib/Target/X86/X86RegisterInfo.cpp",
    '''  const X86Subtarget &Subtarget = MF.getSubtarget<X86Subtarget>();

  const TargetRegisterClass *Super = RC;
''',
    '''  const X86Subtarget &Subtarget = MF.getSubtarget<X86Subtarget>();

  // Never inflate an IA-16 integer class into a 32-bit superclass.  The
  // physical E* registers do not exist on 8086/186/286 targets.
  if (IsIA16 && (X86::GR8RegClass.hasSubClassEq(RC) ||
                 X86::GR16RegClass.hasSubClassEq(RC)))
    return RC;

  const TargetRegisterClass *Super = RC;
''',
)

replace_once(
    "llvm/lib/Target/X86/X86RegisterInfo.cpp",
    '''  if (!Result && IsIA16)
    return RC;  // Return the original class rather than crashing
''',
    '''  if (!Result && IsIA16)
    return nullptr;
''',
)

replace_once(
    "llvm/lib/Target/X86/X86RegisterInfo.cpp",
    '''const MCPhysReg *
X86RegisterInfo::getIPRACSRegs(const MachineFunction *MF) const {
  return Is64Bit ? CSR_IPRA_64_SaveList : CSR_IPRA_32_SaveList;
}
''',
    '''const MCPhysReg *
X86RegisterInfo::getIPRACSRegs(const MachineFunction *MF) const {
  if (IsIA16)
    return CSR_16_SaveList;
  return Is64Bit ? CSR_IPRA_64_SaveList : CSR_IPRA_32_SaveList;
}
''',
)

replace_once(
    "llvm/lib/Target/X86/X86RegisterInfo.cpp",
    '''  if (!ST.is64Bit())
    return llvm::any_of(
               SmallVector<MCRegister>{X86::EAX, X86::ECX, X86::EDX},
               [&](MCRegister &RegA) { return IsSubReg(RegA, Reg); }) ||
           (ST.hasMMX() && X86::VR64RegClass.contains(Reg));
''',
    '''  if (ST.isIA16()) {
    if (MF.getFunction().getCallingConv() != CallingConv::X86_WatCall)
      return false;
    return llvm::any_of(
        SmallVector<MCRegister>{X86::AX, X86::DX, X86::BX, X86::CX},
        [&](MCRegister RegA) { return IsSubReg(RegA, Reg); });
  }

  if (!ST.is64Bit())
    return llvm::any_of(
               SmallVector<MCRegister>{X86::EAX, X86::ECX, X86::EDX},
               [&](MCRegister &RegA) { return IsSubReg(RegA, Reg); }) ||
           (ST.hasMMX() && X86::VR64RegClass.contains(Reg));
''',
)

# ---------------------------------------------------------------------------
# Explicit segmented ELF relocation semantics.
# ---------------------------------------------------------------------------

replace_once(
    "llvm/include/llvm/BinaryFormat/ELFRelocs/IA16.def",
    "ELF_RELOC(R_IA16_SEGRELATIVE, 7)\n",
    "ELF_RELOC(R_IA16_SEGRELATIVE, 7)\n"
    "// Packed 16:16 far pointer: low word is section-relative offset,\n"
    "// high word is the real-mode paragraph of the target section.\n"
    "ELF_RELOC(R_IA16_FAR32,    8)\n",
)

save(
    "lld/ELF/Arch/IA16.cpp",
    r'''//===- IA16.cpp -----------------------------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// IA-16 is a 16-bit x86 target (8086/80186/80286).  Relocations distinguish
// flat absolute values from segment-relative offsets and packed 16:16 far
// pointers.  DOS-format writers can therefore preserve real-mode semantics
// instead of silently treating every address as a flat 16-bit integer.
//
//===----------------------------------------------------------------------===//

#include "OutputSections.h"
#include "Symbols.h"
#include "Target.h"
#include "llvm/BinaryFormat/ELF.h"
#include "llvm/Support/Endian.h"
#include "llvm/Support/MathExtras.h"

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

private:
  uint64_t getParagraphBase(const Relocation &rel, uint64_t val) const;
};
} // namespace

IA16::IA16(Ctx &ctx) : TargetInfo(ctx) {
  trapInstr = {0xcc, 0xcc, 0xcc, 0xcc};
  symbolicRel = R_IA16_16;
  defaultMaxPageSize = 1;
  defaultCommonPageSize = 1;
  defaultImageBase = 0;
}

RelExpr IA16::getRelExpr(RelType type, const Symbol &s,
                         const uint8_t *loc) const {
  switch (type) {
  case R_IA16_16:
  case R_IA16_OFF16:
  case R_IA16_SEG16:
  case R_IA16_SEGRELATIVE:
  case R_IA16_FAR32:
  case R_IA16_8:
    return R_ABS;
  case R_IA16_PC16:
  case R_IA16_PC8:
    return R_PC;
  case R_IA16_NONE:
    return R_NONE;
  default:
    Err(ctx) << getErrorLoc(ctx, loc) << "unknown relocation (" << type
             << ") against symbol " << &s;
    return R_NONE;
  }
}

int64_t IA16::getImplicitAddend(const uint8_t *buf, RelType type) const {
  switch (type) {
  case R_IA16_16:
  case R_IA16_OFF16:
  case R_IA16_PC16:
  case R_IA16_SEG16:
  case R_IA16_SEGRELATIVE:
    return SignExtend64<16>(read16le(buf));
  case R_IA16_FAR32:
    return SignExtend64<32>(read32le(buf));
  case R_IA16_8:
  case R_IA16_PC8:
    return SignExtend64<8>(*buf);
  case R_IA16_NONE:
    return 0;
  default:
    InternalErr(ctx, buf) << "cannot read addend for relocation " << type;
    return 0;
  }
}

uint64_t IA16::getParagraphBase(const Relocation &rel, uint64_t val) const {
  if (rel.sym)
    if (OutputSection *sec = rel.sym->getOutputSection())
      return alignDown(sec->addr, uint64_t(16));
  return alignDown(val, uint64_t(16));
}

void IA16::relocate(uint8_t *loc, const Relocation &rel, uint64_t val) const {
  switch (rel.type) {
  case R_IA16_NONE:
    return;
  case R_IA16_16:
    checkIntUInt(ctx, loc, val, 16, rel);
    write16le(loc, val);
    return;
  case R_IA16_PC16:
    // 16-bit near branches wrap IP.  Accept the same conservative 17-bit
    // range used by LLD's established R_386_PC16 implementation.
    checkInt(ctx, loc, val, 17, rel);
    write16le(loc, val);
    return;
  case R_IA16_OFF16:
  case R_IA16_SEGRELATIVE: {
    uint64_t base = getParagraphBase(rel, val);
    if (val < base) {
      Err(ctx) << getErrorLoc(ctx, loc)
               << "IA-16 segment-relative relocation underflows its segment";
      return;
    }
    uint64_t off = val - base;
    checkIntUInt(ctx, loc, off, 16, rel);
    write16le(loc, off);
    return;
  }
  case R_IA16_SEG16: {
    uint64_t paragraph = getParagraphBase(rel, val) >> 4;
    checkIntUInt(ctx, loc, paragraph, 16, rel);
    write16le(loc, paragraph);
    return;
  }
  case R_IA16_FAR32: {
    uint64_t base = getParagraphBase(rel, val);
    if (val < base) {
      Err(ctx) << getErrorLoc(ctx, loc)
               << "IA-16 far-pointer relocation underflows its segment";
      return;
    }
    uint64_t off = val - base;
    uint64_t paragraph = base >> 4;
    checkIntUInt(ctx, loc, off, 16, rel);
    checkIntUInt(ctx, loc + 2, paragraph, 16, rel);
    write16le(loc, off);
    write16le(loc + 2, paragraph);
    return;
  }
  case R_IA16_8:
    checkIntUInt(ctx, loc, val, 8, rel);
    *loc = val;
    return;
  case R_IA16_PC8:
    checkInt(ctx, loc, val, 8, rel);
    *loc = val;
    return;
  default:
    Err(ctx) << getErrorLoc(ctx, loc) << "unrecognized relocation " << rel.type;
  }
}

void elf::setIA16TargetInfo(Ctx &ctx) { ctx.target.reset(new IA16(ctx)); }
''',
)

replace_once(
    "llvm/lib/Target/X86/MCTargetDesc/X86ELFObjectWriter.cpp",
    '''    case RT64_32:
    case RT64_32S:
      // In small model, 32-bit relocations can be truncated to 16-bit.
      // These arise from data tables, switch jump tables, and debug info.
      return IsPCRel ? ELF::R_IA16_PC16 : ELF::R_IA16_16;
''',
    '''    case RT64_32:
    case RT64_32S:
      // A four-byte symbolic value on IA-16 is a packed 16:16 far pointer.
      // Never truncate it to R_IA16_16: that silently discarded the segment
      // half in compact/large memory models.
      if (IsPCRel) {
        reportError(Fixup.getLoc(),
                    "32-bit PC-relative relocation is unsupported for IA-16");
        return ELF::R_IA16_NONE;
      }
      return ELF::R_IA16_FAR32;
''',
)

# ---------------------------------------------------------------------------
# OMF writer owns its segment bytes and emits standards-compliant frame=target
# FIXUPP records.
# ---------------------------------------------------------------------------

replace_once(
    "llvm/include/llvm/MC/OMFWriter.h",
    "    ArrayRef<uint8_t> data;\n    uint8_t alignment;\n",
    "    SmallVector<uint8_t, 0> data;\n    uint8_t alignment;\n",
)

replace_once(
    "llvm/lib/MC/OMFWriter.cpp",
    "  seg.data = data;\n",
    "  seg.data.assign(data.begin(), data.end());\n",
)

regex_once(
    "llvm/lib/MC/OMFWriter.cpp",
    r'''        // Fix Data byte:
.*?        // Target index\.
        encodeIndex\(fixBuf, fix\.targetIndex\);
''',
    '''        // Fix Data byte.  Use frame method 5 ("frame = target"), which
        // carries no frame-index field and is accepted by Microsoft LINK,
        // Watcom WLINK, Borland TLINK, and NASM-produced OMF.  The previous
        // encoder claimed a segment/group/external frame and then duplicated
        // the target index as a frame index; external-frame records in
        // particular were malformed for several legacy linkers.
        uint8_t targetMethodLow = fix.targetMethod & 0x03;
        bool noDisp = fix.targetMethod >= 4;
        uint8_t fixData = static_cast<uint8_t>(5u << 4); // frame = target
        if (noDisp)
          fixData |= 0x04; // P=1: target displacement is in LEDATA
        fixData |= targetMethodLow;
        fixBuf.push_back(fixData);

        // Frame method 5 has no frame index.  Only the target index follows.
        encodeIndex(fixBuf, fix.targetIndex);
''',
    flags=re.S,
)

# ---------------------------------------------------------------------------
# Harden legacy image writers.
# ---------------------------------------------------------------------------

replace_once(
    "lld/ELF/Writer.cpp",
    '''          uint16_t relocOfs = static_cast<uint16_t>(imageOff & 0xFFFF);
          uint16_t relocSeg = 0;
          mzRelocations.push_back({relocOfs, relocSeg});
''',
    '''          if (imageOff > 0xFFFFF) {
            Err(ctx) << "MZ relocation site at image offset 0x"
                     << utohexstr(imageOff)
                     << " is outside the 20-bit real-mode load image";
            continue;
          }
          // Any linear byte position within the first megabyte can be
          // represented canonically as paragraph:(low nibble).  This remains
          // valid above 64 KiB and is exactly the pair consumed by DOS's MZ
          // relocation loader.
          uint16_t relocOfs = static_cast<uint16_t>(imageOff & 0xF);
          uint16_t relocSeg = static_cast<uint16_t>(imageOff >> 4);
          mzRelocations.push_back({relocOfs, relocSeg});
''',
)

replace_once(
    "lld/ELF/Writer.cpp",
    '''  hdr.relocTableOfs = 28; // relocation table right after fixed header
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
''',
    '''  hdr.relocTableOfs = 28; // relocation table right after fixed header
  if (mzRelocations.size() > UINT16_MAX) {
    Err(ctx) << "MZ image has too many loader relocations: "
             << mzRelocations.size();
    return;
  }
  hdr.numRelocations = static_cast<uint16_t>(mzRelocations.size());

  // File size in 512-byte pages.
  uint64_t pages = (fileSize + 511) / 512;
  if (pages > UINT16_MAX) {
    Err(ctx) << "MZ image is too large for the 16-bit page-count field";
    return;
  }
  hdr.numPages = static_cast<uint16_t>(pages);
  hdr.lastPageSize = static_cast<uint16_t>(fileSize % 512);

  // Normalize entry CS:IP relative to the DOS load segment.  Unlike the old
  // tiny-only encoding, this remains correct when code crosses 64 KiB.
  uint64_t entryAddr = getEntryAddr(ctx);
  if (entryAddr < baseAddr || entryAddr - baseAddr > 0xFFFFF) {
    Err(ctx) << "MZ entry point is outside the 20-bit load image";
    return;
  }
  uint64_t entryOff = entryAddr - baseAddr;
  hdr.initIP = static_cast<uint16_t>(entryOff & 0xF);
  hdr.initCS = static_cast<uint16_t>(entryOff >> 4);

  // Place a 4 KiB stack immediately after initialized data and BSS.  SS is
  // relative to the image load segment; minAlloc accounts for BSS and stack.
  uint64_t bssBytes = 0;
  for (OutputSection *sec : ctx.outputSections)
    if ((sec->flags & SHF_ALLOC) && sec->type == SHT_NOBITS)
      bssBytes += sec->size;
  uint64_t imageBytes = fileSize - mzHeaderSize;
  uint64_t stackBase = alignTo(imageBytes + bssBytes, uint64_t(16));
  constexpr uint64_t stackBytes = 4096;
  if ((stackBase >> 4) > UINT16_MAX) {
    Err(ctx) << "MZ stack segment is outside the real-mode image";
    return;
  }
  hdr.initSS = static_cast<uint16_t>(stackBase >> 4);
  hdr.initSP = static_cast<uint16_t>(stackBytes);
  uint64_t extraParagraphs = alignTo(bssBytes + stackBytes, uint64_t(16)) / 16;
  if (extraParagraphs > UINT16_MAX) {
    Err(ctx) << "MZ BSS and stack exceed the minAlloc field";
    return;
  }
  hdr.minAlloc = static_cast<uint16_t>(extraParagraphs);
  hdr.maxAlloc = 0xFFFF;
''',
)

# OMF output currently passes a pointer before an allocation to writeTo() and
# intentionally leaks the allocation to keep ArrayRef alive.  Use a valid image
# base and rely on OMFWriter's new owned copy.
replace_once(
    "lld/ELF/Writer.cpp",
    '''      // Allocate a buffer and write section contents into it.
      auto *sectionBuf = new uint8_t[osec->size];
      memset(sectionBuf, 0, osec->size);
      {
        parallel::TaskGroup tg;
        osec->writeTo<ELFT>(ctx, sectionBuf - osec->offset, tg);
      }
      segIdx = omf.addSegment(osec->name, className,
                               ArrayRef<uint8_t>(sectionBuf, osec->size),
                               alignment, SEGCOMB_PUBLIC);
''',
    '''      // writeTo() expects an output-image base, not a section-local
      // pointer.  Allocate enough prefix to make osec->offset valid, then hand
      // OMFWriter the section slice; OMFWriter owns a copy of those bytes.
      SmallVector<uint8_t, 0> sectionImage;
      sectionImage.resize(osec->offset + osec->size, 0);
      {
        parallel::TaskGroup tg;
        osec->writeTo<ELFT>(ctx, sectionImage.data(), tg);
      }
      segIdx = omf.addSegment(
          osec->name, className,
          ArrayRef<uint8_t>(sectionImage).slice(osec->offset, osec->size),
          alignment, SEGCOMB_PUBLIC);
''',
)

# Reject truncating ELKS header fields.
replace_once(
    "lld/ELF/Writer.cpp",
    '''  // Compute entry point relative to text segment base.
  uint64_t entryAddr = getEntryAddr(ctx);
''',
    '''  if (textSize > UINT16_MAX || dataSize > UINT16_MAX ||
      bssSize > UINT16_MAX || textSize + dataSize + bssSize > UINT16_MAX) {
    Err(ctx) << "ELKS image exceeds a 16-bit text/data/BSS header field";
    return;
  }

  // Compute entry point relative to text segment base.
  uint64_t entryAddr = getEntryAddr(ctx);
''',
)

replace_once(
    "lld/ELF/Writer.cpp",
    '''  // Write the ELKS a.out header (32 bytes, little-endian).
''',
    '''  if (entryAddr < textBase || entryAddr - textBase > UINT16_MAX) {
    Err(ctx) << "ELKS entry point is outside the 16-bit text segment";
    return;
  }

  // Write the ELKS a.out header (32 bytes, little-endian).
''',
)

# Validate the option-ROM size byte and require execution to start where BIOS
# actually transfers control (offset 3).  A later tranche adds an explicit
# entry stub for non-leading entry points.
replace_once(
    "lld/ELF/Writer.cpp",
    '''  // Pad to 512-byte boundary (ROM size must be multiple of 512).
  fileSize = alignTo(rawSize, 512);
''',
    '''  // Pad to 512-byte boundary (ROM size must be multiple of 512).
  fileSize = alignTo(rawSize, uint64_t(512));
  if (fileSize / 512 > UINT8_MAX)
    Err(ctx) << "BIOS option ROM exceeds the one-byte 512-byte block count";
''',
)

replace_once(
    "lld/ELF/Writer.cpp",
    '''  // Write ROM signature.
  buf[0] = 0x55;
  buf[1] = 0xAA;
  // Size in 512-byte blocks.
  buf[2] = static_cast<uint8_t>(fileSize / 512);
''',
    '''  // Write ROM signature.
  buf[0] = 0x55;
  buf[1] = 0xAA;
  if (fileSize / 512 > UINT8_MAX) {
    Err(ctx) << "BIOS option ROM block count does not fit in its header";
    return;
  }
  // Size in 512-byte blocks.
  buf[2] = static_cast<uint8_t>(fileSize / 512);

  // The BIOS enters at byte offset 3.  Until an entry trampoline is emitted,
  // reject layouts whose declared entry is elsewhere rather than generating a
  // checksum-valid ROM that starts execution in unrelated bytes.
  uint64_t firstAddr = UINT64_MAX;
  for (OutputSection *sec : ctx.outputSections)
    if (needsOffset(*sec))
      firstAddr = std::min(firstAddr, sec->addr);
  if (firstAddr == UINT64_MAX || getEntryAddr(ctx) != firstAddr) {
    Err(ctx) << "BIOS option ROM entry point must be the first loadable byte";
    return;
  }
''',
)

# Add a lit-level relocation regression covering the new packed far relocation.
save(
    "llvm/test/MC/X86/ia16-segmented-relocs.s",
    r'''# RUN: llvm-mc -triple=ia16-none-elf -filetype=obj %s -o %t
# RUN: llvm-readobj -r %t | FileCheck %s

        .code16
        .text
        .globl  target
target:
        nop

        .data
near_word:
        .word target
far_pointer:
        .long target

# CHECK: Relocations [
# CHECK: R_IA16_16 target
# CHECK: R_IA16_FAR32 target
# CHECK: ]
''',
)

print("IA-16 completion tranche 1 applied")
