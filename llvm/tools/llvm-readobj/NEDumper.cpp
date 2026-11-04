//===-- NEDumper.cpp - NE executable dumper for llvm-readobj --------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "ObjDumper.h"
#include "llvm-readobj.h"
#include "llvm/Object/NEObjectFile.h"
#include "llvm/Support/ScopedPrinter.h"

using namespace llvm;
using namespace object;

namespace {
class NEDumper : public ObjDumper {
public:
  NEDumper(const NEObjectFile *O, ScopedPrinter &Writer)
      : ObjDumper(Writer, O->getFileName()), Obj(O) {}

  void printFileHeaders() override;
  void printSectionHeaders() override;
  void printRelocations() override;
  void printUnwindInfo() override {}
  void printStackMap() const override {}

private:
  void printSymbols(bool) override {}
  void printDynamicSymbols() override {}
  const NEObjectFile *Obj;
};
} // namespace

static void addFlag(std::string &S, const char *N) {
  if (!S.empty())
    S += '|';
  S += N;
}

static std::string flagsToString(uint16_t F) {
  std::string Out;
  addFlag(Out, (F & NE_SEG_DATA) ? "DATA" : "CODE");
  if (F & NE_SEG_MOVEABLE)
    addFlag(Out, "MOVEABLE");
  if (F & NE_SEG_PRELOAD)
    addFlag(Out, "PRELOAD");
  if (F & NE_SEG_RELOCINFO)
    addFlag(Out, "RELOCS");
  if (F & NE_SEG_DISCARD)
    addFlag(Out, "DISCARD");
  return Out;
}

void NEDumper::printFileHeaders() {
  DictScope D(W, "NEHeader");
  W.printString("Format", Obj->getFileFormatName());
  W.printHex("Flags", Obj->getFlags());
  W.printNumber("AutoDataSegment", Obj->getAutoDataSegment());
  W.printHex("HeapSize", Obj->getHeapSize());
  W.printHex("StackSize", Obj->getStackSize());
  W.printHex("StackSS", Obj->getStackSS());
  W.printHex("StackSP", Obj->getStackSP());
  W.printHex("WindowsVersion", Obj->getWindowsVersion());
  for (StringRef Module : Obj->getImportModules())
    W.printString("Module", Module);
  W.printHex("EntryCS", Obj->getEntryCS());

  W.printHex("EntryIP", Obj->getEntryIP());
  W.printNumber("Segments", (uint64_t)Obj->getSegments().size());
}

void NEDumper::printSectionHeaders() {
  ListScope L(W, "Segments");
  auto Segs = Obj->getSegments();
  for (size_t I = 0; I < Segs.size(); ++I) {
    const auto &S = Segs[I];
    DictScope SD(W, ("Segment[" + Twine(I + 1) + "]").str());
    W.printString("Name", S.name);
    W.printHex("FileOffset", S.fileOffset);
    W.printHex("FileSize", S.fileSize);
    W.printHex("AllocSize", S.allocSize);
    W.printString("Flags", flagsToString(S.flags));
  }
}

void NEDumper::printRelocations() {
  ListScope L(W, "Relocations");
  unsigned Index = 0;
  for (const NESegment &S : Obj->getSegments()) {
    ++Index;
    for (const NERelocation &R : S.relocations) {
      DictScope D(W, "Relocation");
      W.printNumber("Segment", Index);
      W.printHex("SourceType", R.sourceType);
      W.printHex("Flags", R.flags);
      W.printHex("SourceOffset", R.sourceOffset);
      W.printHex("Target1", R.target1);
      W.printHex("Target2", R.target2);
      W.printString("Additive", (R.flags & 4) ? "Yes" : "No");
      if ((R.flags & 3) == 1 || (R.flags & 3) == 2) {
        W.printString("Module", R.module);
        if ((R.flags & 3) == 1)
          W.printNumber("Ordinal", R.target2);
        else
          W.printString("Procedure", R.procedure);
      }
    }
  }
}

namespace llvm {
std::unique_ptr<ObjDumper> createNEDumper(const object::NEObjectFile &Obj,
                                          ScopedPrinter &Writer) {
  return std::make_unique<NEDumper>(&Obj, Writer);
}
} // namespace llvm
