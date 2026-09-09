//===-- M68kClassicPascalBaseRename.h - Isolate generic lowering ---------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
///
/// This header is force-included only while compiling M68kISelLowering.cpp.
/// It parses all of that source's ordinary headers before remapping the four
/// method definitions wrapped by M68kClassicPascalResults.cpp. When the source
/// repeats its includes their guards suppress them, so the macros never rewrite
/// declarations in LLVM headers.
///
//===----------------------------------------------------------------------===//

#ifndef LLVM_LIB_TARGET_M68K_M68KCLASSICPASCALBASERENAME_H
#define LLVM_LIB_TARGET_M68K_M68KCLASSICPASCALBASERENAME_H

#include "M68kISelLowering.h"
#include "M68kCallingConv.h"
#include "M68kMachineFunction.h"
#include "M68kSelectionDAGInfo.h"
#include "M68kSubtarget.h"
#include "M68kTargetMachine.h"
#include "M68kTargetObjectFile.h"
#include "MCTargetDesc/M68kMCAsmInfo.h"

#include "llvm/ADT/Statistic.h"
#include "llvm/CodeGen/CallingConvLower.h"
#include "llvm/CodeGen/MachineFrameInfo.h"
#include "llvm/CodeGen/MachineFunction.h"
#include "llvm/CodeGen/MachineInstrBuilder.h"
#include "llvm/CodeGen/MachineJumpTableInfo.h"
#include "llvm/CodeGen/MachineRegisterInfo.h"
#include "llvm/CodeGen/SelectionDAG.h"
#include "llvm/CodeGen/ValueTypes.h"
#include "llvm/IR/CallingConv.h"
#include "llvm/IR/DerivedTypes.h"
#include "llvm/IR/GlobalVariable.h"
#include "llvm/Support/CommandLine.h"
#include "llvm/Support/Debug.h"
#include "llvm/Support/ErrorHandling.h"
#include "llvm/Support/KnownBits.h"
#include "llvm/Support/raw_ostream.h"

#define LowerCall LowerCallBase
#define LowerFormalArguments LowerFormalArgumentsBase
#define CanLowerReturn CanLowerReturnBase
#define LowerReturn LowerReturnBase

#endif // LLVM_LIB_TARGET_M68K_M68KCLASSICPASCALBASERENAME_H
