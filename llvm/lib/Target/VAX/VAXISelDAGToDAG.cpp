//===-- VAXISelDAGToDAG.cpp - VAX DAG->DAG selector ---------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "VAXTargetMachine.h"
#include "llvm/CodeGen/MachineFrameInfo.h"
#include "llvm/CodeGen/MachineFunction.h"
#include "llvm/CodeGen/SelectionDAGISel.h"
#include "llvm/Support/Debug.h"

using namespace llvm;

#define DEBUG_TYPE "vax-isel"
#define PASS_NAME "VAX DAG->DAG Pattern Instruction Selection"

namespace {

class VAXDAGToDAGISel : public SelectionDAGISel {
public:
  explicit VAXDAGToDAGISel(VAXTargetMachine &TM) : SelectionDAGISel(TM) {}

  bool SelectInlineAsmMemoryOperand(const SDValue &Op,
                                    InlineAsm::ConstraintCode ConstraintCode,
                                    std::vector<SDValue> &OutOps) override;
  bool SelectVAXAddr(SDValue Addr, SDValue &Base, SDValue &Disp);

private:
#include "VAXGenDAGISel.inc"

  void Select(SDNode *N) override;

};

class VAXDAGToDAGISelLegacy : public SelectionDAGISelLegacy {
public:
  static char ID;
  explicit VAXDAGToDAGISelLegacy(VAXTargetMachine &TM)
      : SelectionDAGISelLegacy(ID, std::make_unique<VAXDAGToDAGISel>(TM)) {}
};

} // namespace

char VAXDAGToDAGISelLegacy::ID = 0;

INITIALIZE_PASS(VAXDAGToDAGISelLegacy, DEBUG_TYPE, PASS_NAME, false, false)

bool VAXDAGToDAGISel::SelectInlineAsmMemoryOperand(
    const SDValue &Op, InlineAsm::ConstraintCode ConstraintCode,
    std::vector<SDValue> &OutOps) {
  if (ConstraintCode != InlineAsm::ConstraintCode::m)
    return true;
  OutOps.push_back(Op);
  return false;
}

// Keep the base and displacement separate until frame indices are resolved.
bool VAXDAGToDAGISel::SelectVAXAddr(SDValue Addr, SDValue &Base,
                                    SDValue &Disp) {
  SDLoc DL(Addr);
  int64_t Offset = 0;
  if (Addr.getOpcode() == ISD::ADD)
    if (auto *C = dyn_cast<ConstantSDNode>(Addr.getOperand(1))) {
      Offset = C->getSExtValue();
      Addr = Addr.getOperand(0);
    }
  if (auto *FI = dyn_cast<FrameIndexSDNode>(Addr))
    Base = CurDAG->getTargetFrameIndex(FI->getIndex(), MVT::i32);
  else
    Base = Addr;
  Disp = CurDAG->getTargetConstant(Offset, DL, MVT::i32);
  return true;
}

void VAXDAGToDAGISel::Select(SDNode *Node) {
  if (Node->isMachineOpcode())
    return;
  if (Node->getOpcode() == ISD::FrameIndex) {
    SDLoc DL(Node);
    int FI = cast<FrameIndexSDNode>(Node)->getIndex();
    EVT VT = Node->getValueType(0);
    SDValue TFI = CurDAG->getTargetFrameIndex(FI, VT);
    CurDAG->SelectNodeTo(Node, VAX::LEA32, VT, TFI,
                         CurDAG->getTargetConstant(0, DL, MVT::i32));
    return;
  }
  SelectCode(Node);
}

VAXISelDAGToDAGPass::VAXISelDAGToDAGPass(VAXTargetMachine &TM)
    : SelectionDAGISelPass(std::make_unique<VAXDAGToDAGISel>(TM)) {}

FunctionPass *llvm::createVAXISelDagLegacyPass(VAXTargetMachine &TM) {
  return new VAXDAGToDAGISelLegacy(TM);
}
