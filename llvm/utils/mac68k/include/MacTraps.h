//===-- MacTraps.h - Bootstrap classic Macintosh traps ---------*- C -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Only no-argument traps are exposed here.  Parameterized Toolbox traps use the
// classic Pascal stack ABI, which is intentionally not approximated with the
// current SysV-like LLVM M68k C calling convention.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_UTILS_MAC68K_INCLUDE_MACTRAPS_H
#define LLVM_UTILS_MAC68K_INCLUDE_MACTRAPS_H

#include "MacTypes.h"

#define MAC68K_TRAP0(OPCODE)                                                   \
  __asm__ volatile(".word " #OPCODE ::: "cc", "memory")

#if defined(__cplusplus)
[[noreturn]] static inline void MacExitToShell(void) {
#else
_Noreturn static inline void MacExitToShell(void) {
#endif
  MAC68K_TRAP0(0xA9F4);
  __builtin_unreachable();
}

#endif
