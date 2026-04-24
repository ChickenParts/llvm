//===-- MZDump.cpp - MZ-specific dumper -------------------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
///
/// \file
/// DOS MZ .EXE dumper for llvm-objdump.
///
//===----------------------------------------------------------------------===//

#include "llvm-objdump.h"
#include "llvm/Object/MZObjectFile.h"
#include "llvm/Support/Format.h"

using namespace llvm;
using namespace llvm::object;

namespace {
class MZDumper : public objdump::Dumper {
  const MZObjectFile &Obj;

public:
  MZDumper(const MZObjectFile &O) : Dumper(O), Obj(O) {}
  void printPrivateHeaders() override;
};
} // namespace

void MZDumper::printPrivateHeaders() {
  OS << "\nMZ image entry:\n";
  OS << format("  CS:IP = %04x:%04x\n", Obj.getInitCS(), Obj.getInitIP());
  OS << format("  SS:SP = %04x:%04x\n", Obj.getInitSS(), Obj.getInitSP());

  auto Relocs = Obj.getMZRelocations();
  if (!Relocs.empty()) {
    OS << "\nMZ relocation table (" << Relocs.size() << " entries):\n";
    for (const auto &R : Relocs)
      OS << format("  %04x:%04x\n", R.segment, R.offset);
  }
}

std::unique_ptr<objdump::Dumper>
objdump::createMZDumper(const MZObjectFile &Obj) {
  return std::make_unique<MZDumper>(Obj);
}
