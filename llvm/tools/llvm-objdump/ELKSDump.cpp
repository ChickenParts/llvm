//===-- ELKSDump.cpp - ELKS a.out dumper ------------------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
///
/// \file
/// ELKS a.out dumper for llvm-objdump.
///
//===----------------------------------------------------------------------===//

#include "llvm-objdump.h"
#include "llvm/Object/ELKSObjectFile.h"
#include "llvm/Support/Format.h"

using namespace llvm;
using namespace llvm::object;

namespace {
class ELKSDumper : public objdump::Dumper {
  const ELKSObjectFile &Obj;

public:
  ELKSDumper(const ELKSObjectFile &O) : Dumper(O), Obj(O) {}
  void printPrivateHeaders() override;
};
} // namespace

void ELKSDumper::printPrivateHeaders() {
  OS << "\nELKS a.out header:\n";
  OS << format("  text size = 0x%04x (%u bytes)\n", Obj.getTextSize(),
               Obj.getTextSize());
  OS << format("  data size = 0x%04x (%u bytes)\n", Obj.getDataSize(),
               Obj.getDataSize());
  OS << format("  bss size  = 0x%04x (%u bytes)\n", Obj.getBSSSize(),
               Obj.getBSSSize());
  OS << format("  entry     = 0x%04x\n", Obj.getEntryPoint());
}

std::unique_ptr<objdump::Dumper>
objdump::createELKSDumper(const ELKSObjectFile &Obj) {
  return std::make_unique<ELKSDumper>(Obj);
}
