//===-- VAXSelectionDAGInfo.cpp - VAX SelectionDAG Info -------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// This file implements the VAXSelectionDAGInfo class.
//
//===----------------------------------------------------------------------===//

#include "VAXSelectionDAGInfo.h"

#define GET_SDNODE_DESC
#include "VAXGenSDNodeInfo.inc"

#define DEBUG_TYPE "vax-selectiondag-info"

using namespace llvm;

VAXSelectionDAGInfo::VAXSelectionDAGInfo()
    : SelectionDAGGenTargetInfo(VAXGenSDNodeInfo) {}

SDValue VAXSelectionDAGInfo::EmitTargetCodeForMemcpy(
    SelectionDAG & /*DAG*/, const SDLoc & /*dl*/, SDValue /*Chain*/,
    SDValue /*Dst*/, SDValue /*Src*/, SDValue Size, Align /*DstAlign*/,
    Align /*SrcAlign*/, bool /*isVolatile*/, bool /*AlwaysInline*/,
    bool &IsTailCall, MachinePointerInfo /*DstPtrInfo*/,
    MachinePointerInfo /*SrcPtrInfo*/) const {
  IsTailCall = false;
  ConstantSDNode *ConstantSize = dyn_cast<ConstantSDNode>(Size);
  if (!ConstantSize)
    return SDValue();

  return SDValue();
}
