//===------- Targets.h - Declare target feature support ---------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// This file declares things required for construction of a TargetInfo object
// from a target triple. Typically individual targets will need to include from
// here in order to get these functions if required.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_CLANG_LIB_BASIC_TARGETS_H
#define LLVM_CLANG_LIB_BASIC_TARGETS_H

#include "TargetDefines.h"
#include "clang/Basic/TargetInfo.h"

// Targets.cpp owns the TargetInfo factory and includes this file before the
// ordinary X86 target header. Pull in the strengthened IA-16 adapter first,
// then remap only the factory spelling. Keeping this unconditional makes the
// target identical under CMake, GN, Bazel, and direct library builds while
// leaving X86.cpp compiled against the ordinary shared IA16TargetInfo class.
#include "Targets/IA16Retro.h"
#define IA16TargetInfo IA16RetroTargetInfo

#endif // LLVM_CLANG_LIB_BASIC_TARGETS_H
