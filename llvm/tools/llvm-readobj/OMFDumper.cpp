//===-- OMFDumper.cpp - OMF-specific object file dumper -------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Dumper for Intel/Microsoft OMF object files exposed via
// OMFObjectFileAdapter.  Mirrors the llvm-objdump OMF dumper but prints
// through llvm-readobj's ScopedPrinter so output matches the surrounding
// JSON / structured-text idiom.
//
//===----------------------------------------------------------------------===//

#include "ObjDumper.h"
#include "llvm-readobj.h"
#include "llvm/Object/OMF.h"
#include "llvm/Object/OMFObjectFileAdapter.h"
#include "llvm/Support/ScopedPrinter.h"

using namespace llvm;
using namespace object;

namespace {
class OMFDumper : public ObjDumper {
public:
  OMFDumper(const OMFObjectFileAdapter *O, ScopedPrinter &Writer)
      : ObjDumper(Writer, O->getFileName()), Obj(O) {}

  void printFileHeaders() override;
  void printSectionHeaders() override;
  void printRelocations() override;
  // OMF has no unwind / stack-map concepts — accept the request silently
  // so --all doesn't need to know this is an OMF-specific limitation.
  void printUnwindInfo() override {}
  void printStackMap() const override {}

private:
  void printSymbols(bool ExtraSymInfo) override;
  void printDynamicSymbols() override { llvm_unreachable("unimplemented"); }

  const OMFObjectFileAdapter *Obj;

  static StringRef lookupName(ArrayRef<std::string> LNames, uint16_t Idx) {
    return Idx < LNames.size() ? StringRef(LNames[Idx])
                               : StringRef("<invalid>");
  }
};
} // namespace

void OMFDumper::printFileHeaders() {
  const omf::OMFObjectFile &OMF = Obj->getOMF();
  DictScope D(W, "FileHeader");
  W.printString("Format", Obj->getFileFormatName());
  W.printString("Module", OMF.getModuleName());

  auto LNames = OMF.getLNames();
  if (LNames.size() > 1) {
    ListScope L(W, "LNAMES");
    for (size_t I = 1; I < LNames.size(); ++I)
      W.startLine() << "[" << I << "] " << LNames[I] << "\n";
  }

  auto Groups = OMF.getGrpdefs();
  if (Groups.size() > 1) {
    ListScope L(W, "Groups");
    auto Segs = OMF.getSegdefs();
    for (size_t I = 1; I < Groups.size(); ++I) {
      const auto &G = Groups[I];
      DictScope GD(W, ("Group[" + Twine(I) + "]").str());
      W.printString("Name", lookupName(LNames, G.nameIndex));
      ListScope SL(W, "Segments");
      for (uint16_t SI : G.segIndices) {
        if (SI < Segs.size())
          W.startLine() << lookupName(LNames, Segs[SI].nameIndex) << "\n";
      }
    }
  }

  W.printNumber("LEDATA records", (uint64_t)OMF.getLedataRecords().size());
  W.printNumber("FIXUPP records", (uint64_t)OMF.getFixups().size());
}

void OMFDumper::printSectionHeaders() {
  const omf::OMFObjectFile &OMF = Obj->getOMF();
  auto Segs = OMF.getSegdefs();
  auto LNames = OMF.getLNames();
  ListScope L(W, "Sections");
  for (size_t I = 1; I < Segs.size(); ++I) {
    const auto &S = Segs[I];
    DictScope SD(W, ("SEGDEF[" + Twine(I) + "]").str());
    W.printString("Name", lookupName(LNames, S.nameIndex));
    W.printString("Class", lookupName(LNames, S.classIndex));
    W.printHex("Length", S.length);
    W.printNumber("Alignment", S.alignment);
    W.printNumber("Combination", S.combination);
    W.printBoolean("USE32", S.use32);
  }
}

void OMFDumper::printSymbols(bool /*ExtraSymInfo*/) {
  const omf::OMFObjectFile &OMF = Obj->getOMF();
  auto Segs = OMF.getSegdefs();
  auto LNames = OMF.getLNames();
  ListScope L(W, "Symbols");

  for (const auto &P : OMF.getPubdefs()) {
    DictScope D(W, "Symbol");
    W.printString("Kind", StringRef("PUBDEF"));
    W.printString("Name", P.name);
    W.printHex("Offset", P.offset);
    StringRef SegName =
        (P.segIndex && P.segIndex < Segs.size())
            ? lookupName(LNames, Segs[P.segIndex].nameIndex)
            : StringRef(P.segIndex == 0 ? "<absolute>" : "<invalid>");
    W.printString("Segment", SegName);
  }
  for (const auto &E : OMF.getExtdefs()) {
    DictScope D(W, "Symbol");
    StringRef Kind;
    switch (E.kind) {
    case omf::ExtdefKind::External:
      Kind = "EXTDEF";
      break;
    case omf::ExtdefKind::Communal:
      Kind = "COMDEF";
      break;
    case omf::ExtdefKind::ComdatReference:
      Kind = "CEXTDEF";
      break;
    }
    W.printString("Kind", Kind);
    W.printString("Name", E.name);
    if (E.kind == omf::ExtdefKind::Communal) {
      W.printBoolean("FarCommunal", E.isFarCommunal);
      W.printHex("Size", E.size);
    }
  }
}

void OMFDumper::printRelocations() {
  const omf::OMFObjectFile &OMF = Obj->getOMF();
  auto LNames = OMF.getLNames();
  auto Segs = OMF.getSegdefs();
  auto Exts = OMF.getExtdefs();
  auto Ledatas = OMF.getLedataRecords();

  ListScope L(W, "Relocations");
  for (const auto &F : OMF.getFixups()) {
    DictScope FD(W, "Fixup");
    uint16_t InSeg = (F.ledataIndex < Ledatas.size())
                         ? Ledatas[F.ledataIndex].segIndex
                         : 0;
    W.printString("InSegment", InSeg && InSeg < Segs.size()
                                   ? lookupName(LNames, Segs[InSeg].nameIndex)
                                   : StringRef("<invalid>"));
    W.printHex("Offset", F.locationOffset);
    W.printNumber("Location", (uint32_t)F.locationType);
    W.printBoolean("SelfRelative", F.isSelfRelative);

    uint8_t Method = F.fixMethod & 0x03;
    const char *MethName = "?";
    StringRef Target("?");
    if (Method == 0) {
      MethName = "SEGMENT";
      if (F.targetIndex > 0 && F.targetIndex < Segs.size())
        Target = lookupName(LNames, Segs[F.targetIndex].nameIndex);
    } else if (Method == 1) {
      auto Groups = OMF.getGrpdefs();
      MethName = "GROUP";
      if (F.targetIndex > 0 && F.targetIndex < Groups.size())
        Target = lookupName(LNames, Groups[F.targetIndex].nameIndex);
    } else if (Method == 2) {
      MethName = "EXTERNAL";
      if (F.targetIndex > 0 && F.targetIndex - 1u < Exts.size())
        Target = Exts[F.targetIndex - 1].name;
    }
    W.printString("TargetMethod", StringRef(MethName));
    W.printString("Target", Target);
    if (F.displacement)
      W.printHex("Displacement", (uint32_t)F.displacement);
  }
}

namespace llvm {
std::unique_ptr<ObjDumper>
createOMFDumper(const object::OMFObjectFileAdapter &Obj, ScopedPrinter &Writer) {
  return std::make_unique<OMFDumper>(&Obj, Writer);
}
} // namespace llvm
