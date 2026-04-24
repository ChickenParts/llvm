//===- lib/MC/MCOMFStreamer.cpp - OMF Object Output -----------*- C++ -*---===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Minimal streamer for Intel/Microsoft OMF object output.
//
//===----------------------------------------------------------------------===//

#include "llvm/MC/MCOMFStreamer.h"
#include "llvm/MC/MCAsmBackend.h"
#include "llvm/MC/MCAssembler.h"
#include "llvm/MC/MCCodeEmitter.h"
#include "llvm/MC/MCObjectWriter.h"
#include "llvm/MC/MCOMFObjectWriter.h"
#include "llvm/MC/MCSymbol.h"
#include "llvm/MC/TargetRegistry.h"

using namespace llvm;

static OMFObjectWriter &getOMFWriter(MCAssembler &A) {
  return static_cast<OMFObjectWriter &>(A.getWriter());
}

bool MCOMFStreamer::emitSymbolAttribute(MCSymbol *Symbol,
                                        MCSymbolAttr Attribute) {
  getAssembler().registerSymbol(*Symbol);
  switch (Attribute) {
  case MCSA_Global:
  case MCSA_Weak:
  case MCSA_WeakDefinition:
  case MCSA_WeakDefAutoPrivate:
    getOMFWriter(getAssembler()).markGlobal(Symbol);
    return true;
  default:
    return true;
  }
}

void MCOMFStreamer::emitCommonSymbol(MCSymbol *Symbol, uint64_t Size,
                                     Align ByteAlignment) {
  getAssembler().registerSymbol(*Symbol);
  getOMFWriter(getAssembler()).markGlobal(Symbol);
  Symbol->setCommon(Size, ByteAlignment);
}

MCStreamer *llvm::createOMFStreamer(MCContext &Context,
                                    std::unique_ptr<MCAsmBackend> TAB,
                                    std::unique_ptr<MCObjectWriter> OW,
                                    std::unique_ptr<MCCodeEmitter> Emitter) {
  return new MCOMFStreamer(Context, std::move(TAB), std::move(OW),
                           std::move(Emitter));
}
