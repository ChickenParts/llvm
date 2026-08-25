//===--- Targets.cpp - Implement target feature support -------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Keep the upstream-style target factory in TargetsBase.cpp and select the
// extended IA-16 frontend policy at preprocessing time.  This isolates the
// retro-x86 additions from the large multi-target factory and keeps rebases
// reviewable.
//
//===----------------------------------------------------------------------===//

#include "Targets/X86.h"
#include "Targets/X86IA16Extended.h"

#define IA16TargetInfo IA16ExtendedTargetInfo
#include "TargetsBase.cpp"
#undef IA16TargetInfo
