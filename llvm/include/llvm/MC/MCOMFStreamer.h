//===-- MCOMFStreamer.h - MC OMF Object File Streamer ----------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_MC_MCOMFSTREAMER_H
#define LLVM_MC_MCOMFSTREAMER_H

#include "llvm/MC/MCObjectStreamer.h"

namespace llvm {

class MCAsmBackend;
class MCCodeEmitter;
class MCContext;
class MCObjectWriter;

/// Minimal MCObjectStreamer for emitting Intel/Microsoft OMF object files.
///
/// OMF has no notion of most ELF/COFF symbol attributes (.hidden, .weak,
/// .type), so this streamer accepts but ignores them.  The concrete record
/// emission happens in the paired MCObjectWriter.
class MCOMFStreamer : public MCObjectStreamer {
public:
  MCOMFStreamer(MCContext &Context, std::unique_ptr<MCAsmBackend> TAB,
                std::unique_ptr<MCObjectWriter> OW,
                std::unique_ptr<MCCodeEmitter> Emitter)
      : MCObjectStreamer(Context, std::move(TAB), std::move(OW),
                         std::move(Emitter)) {}

  bool emitSymbolAttribute(MCSymbol *Symbol, MCSymbolAttr Attribute) override;
  void emitCommonSymbol(MCSymbol *Symbol, uint64_t Size,
                        Align ByteAlignment) override;
  void emitZerofill(MCSection *Section, MCSymbol *Symbol, uint64_t Size,
                    Align ByteAlignment, SMLoc Loc) override {}
};

LLVM_ABI MCStreamer *createOMFStreamer(MCContext &Context,
                                       std::unique_ptr<MCAsmBackend> TAB,
                                       std::unique_ptr<MCObjectWriter> OW,
                                       std::unique_ptr<MCCodeEmitter> Emitter);

} // namespace llvm

#endif // LLVM_MC_MCOMFSTREAMER_H
