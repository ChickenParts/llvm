//===-- VAXISelDAGToDAG.cpp - VAX DAG->DAG selector ---------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "MCTargetDesc/VAXBaseInfo.h"
#include "VAXISelLowering.h"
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
  if (Addr.getOpcode() == ISD::ADD) {
    unsigned BaseOperand = 0;
    auto *C = dyn_cast<ConstantSDNode>(Addr.getOperand(1));
    if (!C) {
      C = dyn_cast<ConstantSDNode>(Addr.getOperand(0));
      BaseOperand = 1;
    }
    if (C) {
      Offset = C->getSExtValue();
      Addr = Addr.getOperand(BaseOperand);
    }
  }
  if (Addr.getOpcode() == VAXISD::WRAPPER) {
    SDValue Symbol = Addr.getOperand(0);
    const auto *GA = dyn_cast<GlobalAddressSDNode>(Symbol);
    // Keep a displacement from a GOT address separate from the relocation
    // so the linker can use one slot for all references to the symbol.
    if (!Offset || !GA || GA->getTargetFlags() != VAXII::MO_GOT32)
      Addr = Symbol;
  }
  if (auto *FI = dyn_cast<FrameIndexSDNode>(Addr))
    Base = CurDAG->getTargetFrameIndex(FI->getIndex(), MVT::i32);
  else
    Base = Addr;
  Disp = CurDAG->getSignedTargetConstant(Offset, DL, MVT::i32);
  return true;
}

void VAXDAGToDAGISel::Select(SDNode *Node) {
  if (Node->isMachineOpcode())
    return;
  if (Node->getOpcode() == ISD::ADD &&
      (Node->getOperand(0).getOpcode() == VAXISD::WRAPPER ||
       Node->getOperand(1).getOpcode() == VAXISD::WRAPPER) &&
      (isa<ConstantSDNode>(Node->getOperand(0)) ||
       isa<ConstantSDNode>(Node->getOperand(1)))) {
    SDValue Base, Disp;
    if (SelectVAXAddr(SDValue(Node, 0), Base, Disp)) {
      CurDAG->SelectNodeTo(Node, VAX::LEA32, Node->getValueType(0), Base,
                           Disp);
      return;
    }
  }
  if (Node->getOpcode() == ISD::FrameIndex) {
    SDLoc DL(Node);
    int FI = cast<FrameIndexSDNode>(Node)->getIndex();
    EVT VT = Node->getValueType(0);
    SDValue TFI = CurDAG->getTargetFrameIndex(FI, VT);
    CurDAG->SelectNodeTo(Node, VAX::LEA32, VT, TFI,
                         CurDAG->getTargetConstant(0, DL, MVT::i32));
    return;
  }
  if (Node->getOpcode() == VAXISD::CALL) {
    // Preserve the register mask and optional argument registers/glue after
    // the encoded argument count and call target.
    SmallVector<SDValue, 8> Ops{Node->getOperand(2), Node->getOperand(1)};
    unsigned End = Node->getNumOperands();
    bool HasGlue = Node->getOperand(End - 1).getValueType() == MVT::Glue;
    for (unsigned I = 3; I != End - HasGlue; ++I)
      Ops.push_back(Node->getOperand(I));
    Ops.push_back(Node->getOperand(0));
    if (HasGlue)
      Ops.push_back(Node->getOperand(End - 1));
    CurDAG->SelectNodeTo(Node, VAX::CALLS, Node->getVTList(), Ops);
    return;
  }
  if (Node->getOpcode() == VAXISD::SET_FLAG) {
    CurDAG->SelectNodeTo(Node, VAX::CMPL, MVT::Glue, Node->getOperand(0),
                         Node->getOperand(1));
    return;
  }
  if (Node->getOpcode() == VAXISD::BR_CC) {
    unsigned Opcode = cast<ConstantSDNode>(Node->getOperand(2))->getZExtValue();
    CurDAG->SelectNodeTo(Node, Opcode, MVT::Other, Node->getOperand(1),
                         Node->getOperand(0), Node->getOperand(3));
    return;
  }
  if (Node->getOpcode() == ISD::BRIND) {
    CurDAG->SelectNodeTo(Node, VAX::JMP, MVT::Other, Node->getOperand(1),
                         Node->getOperand(0));
    return;
  }
  SelectCode(Node);
}

VAXISelDAGToDAGPass::VAXISelDAGToDAGPass(VAXTargetMachine &TM)
    : SelectionDAGISelPass(std::make_unique<VAXDAGToDAGISel>(TM)) {}

FunctionPass *llvm::createVAXISelDagLegacyPass(VAXTargetMachine &TM) {
  return new VAXDAGToDAGISelLegacy(TM);
}
