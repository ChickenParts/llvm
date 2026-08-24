//===-- X86.td - X86 target definition entry point ---------*- tablegen -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Keep the canonical X86 target description byte-for-byte in X86Base.td and
// append the fork's IA-16 processor aliases from one shared file. CMake, GN,
// and Bazel all use X86.td as a TableGen entry point.
//
//===----------------------------------------------------------------------===//

include "X86Base.td"
include "X86IA16Aliases.td"
