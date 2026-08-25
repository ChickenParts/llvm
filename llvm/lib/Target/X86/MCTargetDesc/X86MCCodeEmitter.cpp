//===- X86MCCodeEmitter.cpp - Validate and encode X86 instructions -------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Keep the generated X86 encoder implementation isolated from the IA-16 CPU
// floor policy.  The wrapper validates the final MCInst, after instruction
// selection, pseudo expansion, assembler matching, and encoding optimization,
// so neither direct assembly nor compiler-generated code can silently emit an
// instruction newer than the selected 8086 through Pentium MMX floor.
//
//===----------------------------------------------------------------------===//

#define createX86MCCodeEmitter createX86MCCodeEmitterImpl
#include "X86MCCodeEmitter.inc"
#undef createX86MCCodeEmitter

#include "MCTargetDesc/X86IA16CPUFloor.h"
#include "llvm/ADT/Twine.h"
#include <memory>
#include <utility>

namespace llvm {
MCCodeEmitter *createX86MCCodeEmitter(const MCInstrInfo &MCII,
                                      MCContext &Ctx);
} // namespace llvm

namespace {

class X86IA16ValidatingCodeEmitter final : public MCCodeEmitter {
  std::unique_ptr<MCCodeEmitter> Inner;
  const MCInstrInfo &MCII;
  MCContext &Ctx;

public:
  X86IA16ValidatingCodeEmitter(std::unique_ptr<MCCodeEmitter> Inner,
                               const MCInstrInfo &MCII, MCContext &Ctx)
      : Inner(std::move(Inner)), MCII(MCII), Ctx(Ctx) {}

  void reset() override { Inner->reset(); }

  void encodeInstruction(const MCInst &Inst, SmallVectorImpl<char> &CB,
                         SmallVectorImpl<MCFixup> &Fixups,
                         const MCSubtargetInfo &STI) const override {
    if (STI.hasFeature(X86::Is16Bit)) {
      X86IA16CPUFloor Floor = getX86IA16CPUFloor(Inst, MCII);
      if (!isX86IA16CPUFloorAvailable(Floor, STI)) {
        Ctx.reportError(Inst.getLoc(),
                        Twine("instruction requires: ") +
                            getX86IA16CPUFloorName(Floor));
        return;
      }
    }

    Inner->encodeInstruction(Inst, CB, Fixups, STI);
  }
};

} // end anonymous namespace

MCCodeEmitter *llvm::createX86MCCodeEmitter(const MCInstrInfo &MCII,
                                            MCContext &Ctx) {
  return new X86IA16ValidatingCodeEmitter(
      std::unique_ptr<MCCodeEmitter>(
          createX86MCCodeEmitterImpl(MCII, Ctx)),
      MCII, Ctx);
}
