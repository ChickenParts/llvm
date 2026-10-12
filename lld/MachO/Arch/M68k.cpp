//===- M68k.cpp ----------------------------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "InputFiles.h"
#include "Symbols.h"
#include "Target.h"

#include "lld/Common/ErrorHandler.h"
#include "llvm/BinaryFormat/MachO.h"
#include "llvm/Support/Endian.h"

#include <array>

using namespace llvm;
using namespace llvm::MachO;
using namespace llvm::support::endian;
using namespace lld;
using namespace lld::macho;

namespace {
struct M68k : TargetInfo {
  M68k();

  int64_t getEmbeddedAddend(MemoryBufferRef, uint64_t offset,
                            const relocation_info) const override;
  uint64_t getPCRelocationBaseOffset(uint8_t) const override { return 0; }
  relocation_info readRelocationInfo(const uint8_t *buf) const override;
  std::optional<ScatteredRelocationInfo>
  readScatteredRelocationInfo(const uint8_t *buf) const override;
  void writeRelocationInfo(uint8_t *buf,
                           const relocation_info &rel) const override;
  void relocateOne(uint8_t *loc, const Relocation &, uint64_t value,
                   uint64_t relocVA) const override;

  void writeStub(uint8_t *, const Symbol &, uint64_t) const override;
  void writeStubHelperHeader(uint8_t *) const override;
  void writeStubHelperEntry(uint8_t *, const Symbol &,
                            uint64_t entryAddr) const override;
  void writeObjCMsgSendStub(uint8_t *, Symbol *, uint64_t, uint64_t &, uint64_t,
                            Symbol *) const override;
  void relaxGotLoad(uint8_t *, uint8_t) const override;
  uint64_t getPageSize() const override { return 8 * 1024; }
};
} // namespace

static constexpr std::array<RelocAttrs, 1> relocAttrsArray{{
#define B(x) RelocAttrBits::x
    {"VANILLA", B(PCREL_OR_ABSOLUTE) | B(EXTERN) | B(LOCAL) | B(BYTE1) |
                    B(BYTE2) | B(BYTE4)},
#undef B
}};

int64_t M68k::getEmbeddedAddend(MemoryBufferRef mb, uint64_t offset,
                                relocation_info rel) const {
  const auto *buf = reinterpret_cast<const uint8_t *>(mb.getBufferStart());
  const uint8_t *loc = buf + offset + rel.r_address;
  switch (rel.r_length) {
  case 0:
    return static_cast<int8_t>(*loc);
  case 1:
    return static_cast<int16_t>(read16be(loc));
  case 2:
    return static_cast<int32_t>(read32be(loc));
  default:
    fatal("M68k Mach-O relocation has unsupported field width " +
          Twine(1u << rel.r_length));
  }
}

relocation_info M68k::readRelocationInfo(const uint8_t *buf) const {
  relocation_info rel{};
  rel.r_address = static_cast<int32_t>(read32be(buf));

  // Mach-O's M68k bitfields are defined in target (big-endian) bit order.
  // r_extern is bit 4 of the second big-endian word, not a little-endian C++
  // bitfield that can be fixed by swapping the word.
  uint32_t word = read32be(buf + sizeof(uint32_t));
  rel.r_symbolnum = word >> 8;
  rel.r_pcrel = (word >> 7) & 1;
  rel.r_length = (word >> 5) & 3;
  rel.r_extern = (word >> 4) & 1;
  rel.r_type = word & 0xf;
  return rel;
}

std::optional<ScatteredRelocationInfo>
M68k::readScatteredRelocationInfo(const uint8_t *buf) const {
  uint32_t word = read32be(buf);
  if (!(word & R_SCATTERED))
    return std::nullopt;
  return ScatteredRelocationInfo{word & 0x00ffffff,
                                 static_cast<bool>((word >> 30) & 1),
                                 static_cast<uint8_t>((word >> 28) & 3),
                                 static_cast<uint8_t>((word >> 24) & 0xf),
                                 read32be(buf + sizeof(uint32_t))};
}

void M68k::writeRelocationInfo(uint8_t *buf, const relocation_info &rel) const {
  write32be(buf, static_cast<uint32_t>(rel.r_address));
  uint32_t word = (rel.r_symbolnum & 0x00ffffff) << 8 | (rel.r_pcrel & 1) << 7 |
                  (rel.r_length & 3) << 5 | (rel.r_extern & 1) << 4 |
                  (rel.r_type & 0xf);
  write32be(buf + sizeof(uint32_t), word);
}

void M68k::relocateOne(uint8_t *loc, const Relocation &r, uint64_t value,
                       uint64_t relocVA) const {
  if (r.type != GENERIC_RELOC_VANILLA) {
    error("unsupported M68k Mach-O relocation type " + Twine(r.type));
    return;
  }

  // Generic M68k relocations use S + A - P for PC-relative fields, where P is
  // the address of the relocation field itself (the 68k extension word is the
  // PC base for the ordinary displacement forms).
  if (r.pcrel)
    value -= relocVA;

  unsigned bits = 8u << r.length;
  if (r.pcrel)
    checkInt(loc, r, static_cast<int64_t>(value), bits);
  else
    checkUInt(loc, r, value, bits);

  switch (r.length) {
  case 0:
    *loc = static_cast<uint8_t>(value);
    break;
  case 1:
    write16be(loc, value);
    break;
  case 2:
    write32be(loc, value);
    break;
  default:
    llvm_unreachable("validated M68k relocation width");
  }
}

void M68k::writeStub(uint8_t *, const Symbol &, uint64_t) const {
  llvm_unreachable("M68k NeXTSTEP static linking does not use stubs");
}

void M68k::writeStubHelperHeader(uint8_t *) const {
  llvm_unreachable("M68k NeXTSTEP static linking does not use dyld stubs");
}

void M68k::writeStubHelperEntry(uint8_t *, const Symbol &, uint64_t) const {
  llvm_unreachable("M68k NeXTSTEP static linking does not use dyld stubs");
}

void M68k::writeObjCMsgSendStub(uint8_t *, Symbol *, uint64_t, uint64_t &,
                                uint64_t, Symbol *) const {
  error("Objective-C stubs are unsupported for M68k NeXTSTEP output");
}

void M68k::relaxGotLoad(uint8_t *, uint8_t) const {
  error("GOT relocations are unsupported for M68k NeXTSTEP output");
}

M68k::M68k() : TargetInfo(BEILP32()) {
  cpuType = CPU_TYPE_MC680x0;
  cpuSubtype = CPU_SUBTYPE_MC68030;
  pageZeroSize = 8 * 1024;
  modeDwarfEncoding = 0;
  subtractorRelocType = GENERIC_RELOC_INVALID;
  unsignedRelocType = GENERIC_RELOC_VANILLA;
  stubSize = 0;
  stubHelperHeaderSize = 0;
  stubHelperEntrySize = 0;
  objcStubsFastSize = 0;
  objcStubsSmallSize = 0;
  objcStubsFastAlignment = 1;
  objcStubsSmallAlignment = 1;
  relocAttrs = {relocAttrsArray.data(), relocAttrsArray.size()};
}

TargetInfo *macho::createM68kTargetInfo() {
  static M68k targetInfo;
  // Input compatibility raises this to M68040 when any object requires it.
  // Reset between link invocations so a prior link cannot affect this one.
  targetInfo.cpuSubtype = CPU_SUBTYPE_MC68030;
  return &targetInfo;
}
