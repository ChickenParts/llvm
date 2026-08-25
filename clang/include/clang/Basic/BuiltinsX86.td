//===--- BuiltinsX86.td - X86 builtin database wrapper ----------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

// Keep the canonical generated X86 database isolated from the retro extension.
// Do not include the legacy MMX records from BuiltinsX86Base.td: that base is
// also consumed by the X86-64-only shard, which would duplicate every spelling
// when X86_64TargetInfo combines the common and 64-bit builtin tables.
include "clang/Basic/BuiltinsX86Database.td"
include "clang/Basic/BuiltinsX86LegacyMMX.td"
