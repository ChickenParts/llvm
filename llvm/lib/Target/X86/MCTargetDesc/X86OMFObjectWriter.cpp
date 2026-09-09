//===-- X86OMFObjectWriter.cpp - X86 OMF Writer ---------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Target-specific bits of the OMF object writer for IA-16.  The generic MC
// OMF machinery lives in llvm/lib/MC/OMFObjectWriter.cpp; this file only
// classifies MC fixups into the corresponding OMF location types.
//
//===----------------------------------------------------------------------===//

#include "MCTargetDesc/X86MCTargetDesc.h"
#include "MCTargetDesc/X86MCAsmInfo.h"
#include "llvm/MC/MCExpr.h"
#include "llvm/MC/MCValue.h"
#include "llvm/MC/MCFixup.h"
#include "llvm/MC/MCOMFObjectWriter.h"
#include "llvm/MC/OMFWriter.h"

using namespace llvm;
using namespace llvm::object;

namespace {
class X86OMFObjectWriter final : public MCOMFObjectTargetWriter {
public:
  bool translateFixup(const MCFixup &Fixup, uint8_t &LocationType,
                      bool &SelfRelative) const override {
    SelfRelative = Fixup.isPCRel();
    switch (Fixup.getKind()) {
    case FK_Data_1:
      LocationType = omf::FIXLOC_LOBYTE;
      return true;
    case FK_Data_2: {
      MCValue Target;
      const bool IsSegment =
          Fixup.getValue()->evaluateAsRelocatable(Target, nullptr) &&
          Target.getSpecifier() == X86::S_SEG16;
      LocationType = IsSegment ? omf::FIXLOC_BASE : omf::FIXLOC_OFFSET16;
      return true;
    }
    case FK_Data_4:
      // A generic four-byte data field is an OMF 32-bit offset. Segmented
      // 16:16 pointers must be represented by explicit offset/base fixups.
      LocationType = omf::FIXLOC_OFFSET32;
      return true;
    case FK_SecRel_2:
      LocationType = omf::FIXLOC_BASE;
      return true;
    default:
      return false;
    }
  }
};
} // namespace

std::unique_ptr<MCObjectTargetWriter> llvm::createX86OMFObjectWriter() {
  return std::make_unique<X86OMFObjectWriter>();
}
