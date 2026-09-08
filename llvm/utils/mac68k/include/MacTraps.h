//===-- MacTraps.h - Bootstrap classic Macintosh traps ---------*- C -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// These clean-room wrappers bridge LLVM's C ABI to a deliberately small set of
// classic Pascal-stack Toolbox traps. Parameters are pushed explicitly and the
// trap removes them, so no unsupported compiler-level Pascal convention is
// assumed.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_UTILS_MAC68K_INCLUDE_MACTRAPS_H
#define LLVM_UTILS_MAC68K_INCLUDE_MACTRAPS_H

#include "MacTypes.h"

#define MAC68K_TRAP0(OPCODE)                                                   \
  __asm__ volatile(".short " #OPCODE ::: "cc", "memory")

static __inline__ __attribute__((__always_inline__)) void SysBeep(SInt16 duration) {
  __asm__ volatile("move.w %0,-(%%sp)\n\t"
                   ".short 0xA9C8"
                   :
                   : "d"(duration)
                   : "cc", "memory", "d0", "d1", "d2", "a0", "a1");
}

static __inline__ __attribute__((__always_inline__)) void
DebugStr(ConstStr255Param message) {
  __asm__ volatile("move.l %0,-(%%sp)\n\t"
                   ".short 0xABFF"
                   :
                   : "a"(message)
                   : "cc", "memory", "d0", "d1", "d2", "a0", "a1");
}

static __inline__ __attribute__((__always_inline__)) void Debugger(void) {
  MAC68K_TRAP0(0xA9FF);
}

#if defined(__cplusplus)
[[noreturn]] static __inline__ __attribute__((__always_inline__)) void
MacExitToShell(void) {
#else
_Noreturn static __inline__ __attribute__((__always_inline__)) void
MacExitToShell(void) {
#endif
  MAC68K_TRAP0(0xA9F4);
  __builtin_unreachable();
}

#endif
