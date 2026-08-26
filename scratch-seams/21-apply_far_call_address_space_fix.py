#!/usr/bin/env python3
"""Make IA-16 near/far control flow follow code address spaces."""
from __future__ import annotations

from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def replace_once(path: str, old: str, new: str) -> None:
    target = ROOT / path
    text = target.read_text(encoding="utf-8")
    count = text.count(old)
    if count != 1:
        raise RuntimeError(f"{path}: expected one replacement site, found {count}")
    target.write_text(text.replace(old, new), encoding="utf-8")


(ROOT / "llvm/lib/Target/X86/X86IA16CallUtils.h").write_text(
    r'''//===-- X86IA16CallUtils.h - IA-16 near/far call helpers -*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_LIB_TARGET_X86_X86IA16CALLUTILS_H
#define LLVM_LIB_TARGET_X86_X86IA16CALLUTILS_H

#include "llvm/IR/DataLayout.h"
#include "llvm/IR/Function.h"
#include "llvm/IR/Module.h"

namespace llvm {

/// Return whether \p AS represents far IA-16 code in \p DL.
///
/// AS6 is always explicit far code. AS1 is the program/default code address
/// space, whose width follows the selected memory model: 16 bits in
/// tiny/small/compact and 32 bits in medium/large.
inline bool isIA16FarCodeAddressSpace(unsigned AS, const DataLayout &DL) {
  return AS == 6 ||
         (AS == DL.getProgramAddressSpace() &&
          DL.getPointerSizeInBits(AS) == 32);
}

/// Return whether a function is entered with CALL FAR and must return with
/// RETF. Keep the historical X86_Far16 convention as a compatibility spelling,
/// but let the function address space compose independently with cdecl,
/// Pascal, stdcall, and Watcom argument conventions.
inline bool isIA16FarFunction(const Function &F) {
  if (F.getCallingConv() == CallingConv::X86_Far16)
    return true;
  const Module *M = F.getParent();
  return M && isIA16FarCodeAddressSpace(F.getAddressSpace(),
                                        M->getDataLayout());
}

} // namespace llvm

#endif // LLVM_LIB_TARGET_X86_X86IA16CALLUTILS_H
''',
    encoding="utf-8",
)

replace_once(
    "llvm/lib/Target/X86/X86FrameLowering.cpp",
    '''#include "X86InstrBuilder.h"
#include "X86InstrInfo.h"
''',
    '''#include "X86InstrBuilder.h"
#include "X86IA16CallUtils.h"
#include "X86InstrInfo.h"
''',
)

replace_once(
    "llvm/lib/Target/X86/X86FrameLowering.cpp",
    '''  // For X86_Far16, the return address is 4 bytes (CS:IP) instead of 2 bytes.
  // Adjust fixed object offsets by an extra 2 bytes to account for the
  // larger return address.
  if (IsIA16 && MF.getFunction().getCallingConv() == CallingConv::X86_Far16 &&
      IsFixed) {
    Offset += 2;  // Extra 2 bytes for CS pushed by CALL FAR
  }
''',
    '''  // A far IA-16 entry has a four-byte CS:IP return address instead of a
  // two-byte IP. Far-ness follows the function code address space and is
  // independent of its argument/cleanup calling convention.
  if (IsIA16 && isIA16FarFunction(MF.getFunction()) && IsFixed)
    Offset += 2;
''',
)

replace_once(
    "llvm/lib/Target/X86/X86ExpandPseudo.cpp",
    '''#include "X86FrameLowering.h"
#include "X86InstrInfo.h"
''',
    '''#include "X86FrameLowering.h"
#include "X86IA16CallUtils.h"
#include "X86InstrInfo.h"
''',
)

replace_once(
    "llvm/lib/Target/X86/X86ExpandPseudo.cpp",
    '''    bool IsFarCall = MBB.getParent()->getFunction().getCallingConv() ==
                     CallingConv::X86_Far16;
''',
    '''    bool IsFarCall = isIA16FarFunction(MBB.getParent()->getFunction());
''',
)

replace_once(
    "llvm/lib/Target/X86/X86ISelLoweringCall.cpp",
    '''#include "X86FrameLowering.h"
#include "X86ISelLowering.h"
''',
    '''#include "X86FrameLowering.h"
#include "X86IA16CallUtils.h"
#include "X86ISelLowering.h"
''',
)

replace_once(
    "llvm/lib/Target/X86/X86ISelLoweringCall.cpp",
    '''static void errorUnsupported(SelectionDAG &DAG, const SDLoc &dl,
                             const char *Msg) {
  MachineFunction &MF = DAG.getMachineFunction();
  DAG.getContext()->diagnose(
      DiagnosticInfoUnsupported(MF.getFunction(), Msg, dl.getDebugLoc()));
}
''',
    '''static void errorUnsupported(SelectionDAG &DAG, const SDLoc &dl,
                             const char *Msg) {
  MachineFunction &MF = DAG.getMachineFunction();
  DAG.getContext()->diagnose(
      DiagnosticInfoUnsupported(MF.getFunction(), Msg, dl.getDebugLoc()));
}

/// Return whether this IA-16 call target requires CALL FAR. The address space
/// is deliberately orthogonal to the calling convention so far Pascal,
/// stdcall, and Watcom calls retain their argument and cleanup ABIs.
static bool isIA16FarCall(const TargetLowering::CallLoweringInfo &CLI) {
  if (CLI.CallConv == CallingConv::X86_Far16)
    return true;
  if (!CLI.CB)
    return false;
  unsigned AS =
      CLI.CB->getCalledOperand()->getType()->getPointerAddressSpace();
  return isIA16FarCodeAddressSpace(AS, CLI.DAG.getDataLayout());
}
''',
)

replace_once(
    "llvm/lib/Target/X86/X86ISelLoweringCall.cpp",
    '''  const auto *CB                        = CLI.CB;

  MachineFunction &MF = DAG.getMachineFunction();
''',
    '''  const auto *CB                        = CLI.CB;
  const bool IsFarCall = Subtarget.is16Bit() && isIA16FarCall(CLI);

  MachineFunction &MF = DAG.getMachineFunction();
''',
)

replace_once(
    "llvm/lib/Target/X86/X86ISelLoweringCall.cpp",
    '''  } else if (CallConv == CallingConv::X86_Far16) {
    Chain = DAG.getNode(X86ISD::FARCALL, dl, NodeTys, Ops);
''',
    '''  } else if (IsFarCall) {
    Chain = DAG.getNode(X86ISD::FARCALL, dl, NodeTys, Ops);
''',
)

(ROOT / "clang/test/CodeGen/X86/ia16-far-call-address-spaces.c").write_text(
    r'''// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -mmemory-model=small -O1 -S -o - %s | FileCheck %s --check-prefixes=COMMON,DEFAULT-NEAR
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -mmemory-model=medium -O1 -S -o - %s | FileCheck %s --check-prefixes=COMMON,DEFAULT-FAR
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -mmemory-model=compact -O1 -S -o - %s | FileCheck %s --check-prefixes=COMMON,DEFAULT-NEAR
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -mmemory-model=large -O1 -S -o - %s | FileCheck %s --check-prefixes=COMMON,DEFAULT-FAR

// Default code AS1 follows the memory model.
int default_add(int a, int b) __attribute__((noinline)) {
  return a + b;
}

// DEFAULT-NEAR-LABEL: default_add:
// DEFAULT-NEAR: 4(%bp)
// DEFAULT-NEAR: 6(%bp)
// DEFAULT-NEAR: retw
// DEFAULT-NEAR-NOT: lret
// DEFAULT-FAR-LABEL: default_add:
// DEFAULT-FAR: 6(%bp)
// DEFAULT-FAR: 8(%bp)
// DEFAULT-FAR: lretw

// Explicit near code AS5 remains near in every model.
int explicit_near_add(int a, int b)
    __attribute__((address_space(5), noinline)) {
  return a + b;
}

// COMMON-LABEL: explicit_near_add:
// COMMON: 4(%bp)
// COMMON: 6(%bp)
// COMMON: retw
// COMMON-NOT: lret

// Explicit far code AS6 remains far in every model.
int explicit_far_add(int a, int b)
    __attribute__((address_space(6), noinline)) {
  return a + b;
}

// COMMON-LABEL: explicit_far_add:
// COMMON: 6(%bp)
// COMMON: 8(%bp)
// COMMON: lretw

// Far-ness composes with each IA-16 argument convention.
int explicit_far_pascal(int a, int b, int c)
    __attribute__((address_space(6), pascal, noinline)) {
  return a + b + c;
}

// COMMON-LABEL: explicit_far_pascal:
// Pascal is left-to-right: a is furthest from the far return address.
// COMMON: 10(%bp)
// COMMON: 8(%bp)
// COMMON: 6(%bp)
// COMMON: lretw $6

int explicit_far_stdcall(int a, int b)
    __attribute__((address_space(6), stdcall, noinline)) {
  return a - b;
}

// COMMON-LABEL: explicit_far_stdcall:
// COMMON: 6(%bp)
// COMMON: 8(%bp)
// COMMON: lretw $4

int explicit_far_watcall(int a, int b, int c, int d, int e)
    __attribute__((address_space(6), watcall, noinline)) {
  return a + b + c + d + e;
}

// COMMON-LABEL: explicit_far_watcall:
// The fifth Watcom argument is the only stack argument.
// COMMON: 6(%bp)
// COMMON: lretw $2

extern int default_external(int, int);
extern int near_external(int, int) __attribute__((address_space(5)));
extern int far_external(int, int) __attribute__((address_space(6)));

typedef int (__far *far_function_pointer)(int);
typedef int (__near *near_function_pointer)(int);

int call_default_external(int a, int b) {
  return default_external(a, b);
}

// DEFAULT-NEAR-LABEL: call_default_external:
// DEFAULT-NEAR: callw default_external
// DEFAULT-FAR-LABEL: call_default_external:
// DEFAULT-FAR: lcall{{.*}}default_external

int call_near_external(int a, int b) {
  return near_external(a, b);
}

// COMMON-LABEL: call_near_external:
// COMMON: callw near_external

int call_far_external(int a, int b) {
  return far_external(a, b);
}

// COMMON-LABEL: call_far_external:
// COMMON: lcall{{.*}}far_external

int call_far_indirect(far_function_pointer function, int value) {
  return function(value);
}

// COMMON-LABEL: call_far_indirect:
// COMMON: lcall

int call_near_indirect(near_function_pointer function, int value) {
  return function(value);
}

// COMMON-LABEL: call_near_indirect:
// COMMON: callw
// COMMON-NOT: lcall
''',
    encoding="utf-8",
)

print("applied IA-16 far-call address-space fix")
