//===-- ELKSDumper.cpp - ELKS a.out dumper for llvm-readobj ---------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "ObjDumper.h"
#include "llvm-readobj.h"
#include "llvm/Object/ELKSObjectFile.h"
#include "llvm/Support/ScopedPrinter.h"

using namespace llvm;
using namespace object;

namespace {
class ELKSDumper : public ObjDumper {
public:
  ELKSDumper(const ELKSObjectFile *O, ScopedPrinter &Writer)
      : ObjDumper(Writer, O->getFileName()), Obj(O) {}

  void printFileHeaders() override;
  void printSectionHeaders() override;
  void printRelocations() override;
  void printUnwindInfo() override {}
  void printStackMap() const override {}

private:
  void printSymbols(bool) override {}
  void printDynamicSymbols() override {}
  const ELKSObjectFile *Obj;
};
} // namespace

void ELKSDumper::printFileHeaders() {
  DictScope D(W, "ELKSHeader");
  W.printString("Format", Obj->getFileFormatName());
  W.printHex("TextSize", Obj->getTextSize());
  W.printHex("DataSize", Obj->getDataSize());
  W.printHex("BSSSize", Obj->getBSSSize());
  W.printHex("EntryPoint", Obj->getEntryPoint());
}

void ELKSDumper::printSectionHeaders() {
  ListScope L(W, "Sections");
  for (const SectionRef &Sec : Obj->sections()) {
    DictScope SD(W, "Section");
    if (auto N = Sec.getName())
      W.printString("Name", *N);
    W.printHex("Address", Sec.getAddress());
    W.printHex("Size", Sec.getSize());
  }
}

void ELKSDumper::printRelocations() {
  // ELKS a.out images are already-linked; no relocations.
  ListScope L(W, "Relocations");
}

namespace llvm {
std::unique_ptr<ObjDumper> createELKSDumper(const object::ELKSObjectFile &Obj,
                                            ScopedPrinter &Writer) {
  return std::make_unique<ELKSDumper>(&Obj, Writer);
}
} // namespace llvm
