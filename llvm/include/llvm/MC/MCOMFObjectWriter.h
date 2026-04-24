//===-- llvm/MC/MCOMFObjectWriter.h - OMF Object Writer ---------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Interface for writing Intel/Microsoft OMF (.obj) object files from MC.
//
// OMF is the 16-bit DOS object file format used by Watcom, Microsoft, and
// Borland linkers.  The concrete byte-level encoding lives in
// llvm/Object/OMFWriter; this file only provides the MC-side plumbing.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_MC_MCOMFOBJECTWRITER_H
#define LLVM_MC_MCOMFOBJECTWRITER_H

#include "llvm/ADT/DenseSet.h"
#include "llvm/MC/MCObjectWriter.h"
#include "llvm/Support/raw_ostream.h"
#include <memory>

namespace llvm {

class MCFixup;
class MCSymbol;
class MCValue;

/// Base class for target-specific OMF writers.  Target backends subclass this
/// to map MC fixup kinds to OMF location types and target methods.
class MCOMFObjectTargetWriter : public MCObjectTargetWriter {
public:
  Triple::ObjectFormatType getFormat() const override { return Triple::OMF; }
  static bool classof(const MCObjectTargetWriter *W) {
    return W->getFormat() == Triple::OMF;
  }

  /// Translate an MC fixup into OMF location type / self-relative flag.
  /// Returns true on success; Writer fields are filled in. Returns false if
  /// the fixup kind is not representable in OMF.
  virtual bool translateFixup(const MCFixup &Fixup, uint8_t &LocationType,
                              bool &SelfRelative) const = 0;
};

/// MC-level OMF object writer.  The streamer owns the global-symbol set;
/// we expose a typed handle so MCOMFStreamer can flag .globl symbols
/// without carrying its own MCSymbol subclass.
class OMFObjectWriter : public MCObjectWriter {
public:
  /// Mark \p Sym as a public (.globl) symbol.  The writer emits a PUBDEF
  /// for every defined symbol in this set.
  virtual void markGlobal(const MCSymbol *Sym) = 0;
};

/// Construct a new MC-level OMF object writer.
LLVM_ABI std::unique_ptr<MCObjectWriter>
createOMFObjectWriter(std::unique_ptr<MCOMFObjectTargetWriter> MOTW,
                      raw_pwrite_stream &OS);

} // namespace llvm

#endif // LLVM_MC_MCOMFOBJECTWRITER_H
