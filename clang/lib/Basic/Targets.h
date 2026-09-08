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

// Targets.cpp is compiled with this source-local definition.  Pull in the
// strengthened IA-16 adapter before it includes the ordinary X86 header, then
// route only that factory translation unit to the derived target type.  Keeping
// the alias source-local avoids perturbing X86.cpp and the shared X86 target
// implementation.
#ifdef CLANG_IA16_RETRO_TARGET_FACTORY
#include "Targets/IA16Retro.h"
#define IA16TargetInfo IA16RetroTargetInfo
#endif

#endif // LLVM_CLANG_LIB_BASIC_TARGETS_H
