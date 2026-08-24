//===-- X86IA16.td - Legacy IA-16 TableGen entry point ------*- tablegen -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// CMake historically selected this file directly. Keep it as a compatibility
// entry point while sharing both the canonical target description and alias
// records with GN and Bazel.
//
//===----------------------------------------------------------------------===//

include "X86Base.td"
include "X86IA16Aliases.td"
