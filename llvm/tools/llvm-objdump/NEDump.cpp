//===-- NEDump.cpp - NE-specific dumper -------------------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
///
/// \file
/// NE (Windows 3.x / OS/2 1.x 16-bit) dumper for llvm-objdump.
///
//===----------------------------------------------------------------------===//

#include "llvm-objdump.h"
#include "llvm/Object/NEObjectFile.h"
#include "llvm/Support/Format.h"

using namespace llvm;
using namespace llvm::object;

namespace {
class NEDumper : public objdump::Dumper {
  const NEObjectFile &Obj;

public:
  NEDumper(const NEObjectFile &O) : Dumper(O), Obj(O) {}
  void printPrivateHeaders() override;
};
} // namespace

static void appendFlag(std::string &S, const char *Name) {
  if (!S.empty())
    S += '|';
  S += Name;
}

static std::string describeFlags(uint16_t F) {
  std::string Out;
  appendFlag(Out, (F & NE_SEG_DATA) ? "DATA" : "CODE");
  if (F & NE_SEG_MOVEABLE)  appendFlag(Out, "MOVEABLE");
  if (F & NE_SEG_PRELOAD)   appendFlag(Out, "PRELOAD");
  if (F & NE_SEG_RELOCINFO) appendFlag(Out, "RELOCS");
  if (F & NE_SEG_DISCARD)   appendFlag(Out, "DISCARD");
  return Out;
}

void NEDumper::printPrivateHeaders() {
  OS << "\nNE entry point: CS:IP = "
     << format("%04x:%04x", Obj.getEntryCS(), Obj.getEntryIP()) << "\n";

  auto Segs = Obj.getSegments();
  OS << "\nNE segments (" << Segs.size() << "):\n";
  OS << "  idx  name      fileoff   filesz  allocsz  flags\n";
  for (size_t I = 0; I < Segs.size(); ++I) {
    const auto &S = Segs[I];
    OS << format("  %3zu  %-8s  %08x  %6u  %7u  ", I + 1, S.name.c_str(),
                 S.fileOffset, S.fileSize, S.allocSize)
       << describeFlags(S.flags) << "\n";
  }
}

std::unique_ptr<objdump::Dumper>
objdump::createNEDumper(const NEObjectFile &Obj) {
  return std::make_unique<NEDumper>(Obj);
}
