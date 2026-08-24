//===-- X86TargetParser.cpp - Parser for X86 features ---------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Compile the canonical implementation behind private entry-point names. The
// IA-16 overlay exports the public names after normalizing numeric 386/486 CPU
// spellings. Keeping the renaming here makes CMake, GN, and Bazel equivalent.
//
//===----------------------------------------------------------------------===//

#define parseArchX86 parseArchX86Base
#define parseTuneCPU parseTuneCPUBase
#define fillValidCPUArchList fillValidCPUArchListBase
#define fillValidTuneCPUList fillValidTuneCPUListBase
#define getFeaturesForCPU getFeaturesForCPUBase

#include "llvm/TargetParser/X86TargetParserImpl.def"

#undef getFeaturesForCPU
#undef fillValidTuneCPUList
#undef fillValidCPUArchList
#undef parseTuneCPU
#undef parseArchX86
