//===-- MZDumper.cpp - MZ EXE dumper for llvm-readobj ---------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "ObjDumper.h"
#include "llvm-readobj.h"
#include "llvm/Object/MZObjectFile.h"
#include "llvm/Support/ScopedPrinter.h"

using namespace llvm;
using namespace object;

namespace {
class MZDumper : public ObjDumper {
public:
  MZDumper(const MZObjectFile *O, ScopedPrinter &Writer)
      : ObjDumper(Writer, O->getFileName()), Obj(O) {}

  void printFileHeaders() override;
  void printSectionHeaders() override;
  void printRelocations() override;
  void printUnwindInfo() override {}
  void printStackMap() const override {}

private:
  void printSymbols(bool) override {}
  void printDynamicSymbols() override {}
  const MZObjectFile *Obj;
};
} // namespace

void MZDumper::printFileHeaders() {
  DictScope D(W, "MZHeader");
  W.printString("Format", Obj->getFileFormatName());
  W.printHex("InitCS", Obj->getInitCS());
  W.printHex("InitIP", Obj->getInitIP());
  W.printHex("InitSS", Obj->getInitSS());
  W.printHex("InitSP", Obj->getInitSP());
  W.printNumber("Relocations", (uint64_t)Obj->getMZRelocations().size());
}

void MZDumper::printSectionHeaders() {
  ListScope L(W, "Sections");
  for (const SectionRef &Sec : Obj->sections()) {
    DictScope SD(W, "Section");
    if (auto N = Sec.getName())
      W.printString("Name", *N);
    W.printHex("Address", Sec.getAddress());
    W.printHex("Size", Sec.getSize());
  }
}

void MZDumper::printRelocations() {
  ListScope L(W, "Relocations");
  for (const auto &R : Obj->getMZRelocations()) {
    DictScope RD(W, "Relocation");
    W.printHex("Segment", R.segment);
    W.printHex("Offset", R.offset);
  }
}

namespace llvm {
std::unique_ptr<ObjDumper> createMZDumper(const object::MZObjectFile &Obj,
                                          ScopedPrinter &Writer) {
  return std::make_unique<MZDumper>(&Obj, Writer);
}
} // namespace llvm
