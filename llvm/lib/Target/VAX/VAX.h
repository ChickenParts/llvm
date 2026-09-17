//===-- VAX.h - Top-level interface for VAX representation --*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// This file contains the entry points for global functions defined in the LLVM
// VAX back-end.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_LIB_TARGET_VAX_VAX_H
#define LLVM_LIB_TARGET_VAX_VAX_H

#include "llvm/CodeGen/MachineFunctionAnalysisManager.h"
#include "llvm/CodeGen/SelectionDAGISel.h"
#include "llvm/IR/Analysis.h"
#include "llvm/IR/PassManager.h"
#include "llvm/Pass.h"

namespace llvm {
// Target SDNode opcodes are generated from VAXInstrInfo.td.
// Canonical VAXISD enum lives in VAXGenSDNodeInfo.inc via
// VAXSelectionDAGInfo.h (GET_SDNODE_ENUM). Do not redeclare it here;
// translation units needing opcodes include "VAXSelectionDAGInfo.h".
namespace VAXISD {}
class FunctionPass;
class VAXTargetMachine;
class PassRegistry;

// createVAXISelDagPass - This pass converts a legalized DAG into a
// VAX-specific DAG, ready for instruction scheduling.
class VAXISelDAGToDAGPass : public SelectionDAGISelPass {
public:
  VAXISelDAGToDAGPass(VAXTargetMachine &TM);
};

FunctionPass *createVAXISelDagLegacyPass(VAXTargetMachine &TM);

void initializeVAXAsmPrinterPass(PassRegistry &);
void initializeVAXDAGToDAGISelLegacyPass(PassRegistry &);

} // namespace llvm

#endif // LLVM_LIB_TARGET_VAX_VAX_H
