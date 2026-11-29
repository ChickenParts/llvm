//===-- Definition of DOS signal number macros ---------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_LIBC_MACROS_DOS_SIGNAL_MACROS_H
#define LLVM_LIBC_MACROS_DOS_SIGNAL_MACROS_H

#include "../../__llvm-libc-common.h"

// These are the ISO C signals implemented by the native DOS32 profile.
#define SIGINT 2
#define SIGILL 4
#define SIGABRT 6
#define SIGFPE 8
#define SIGSEGV 11
#define SIGTERM 15
// DOS32 sigset_t stores one 32-bit word of signal membership bits.
#define NSIG 33
#define _NSIG NSIG
#define __NSIGSET_WORDS 1

// POSIX signal-mask operations.
#define SIG_BLOCK 0
#define SIG_UNBLOCK 1
#define SIG_SETMASK 2

// sigaction flags and siginfo codes supported by the DOS32 signal runtime.
#define SA_SIGINFO 0x00000004
#define SI_USER 0
#define SI_TKILL (-6)
#define SI_KERNEL 128

#define SIG_ERR __LLVM_LIBC_CAST(reinterpret_cast, void (*)(int), -1)
#define SIG_DFL __LLVM_LIBC_CAST(reinterpret_cast, void (*)(int), 0)
#define SIG_IGN __LLVM_LIBC_CAST(reinterpret_cast, void (*)(int), 1)

#endif // LLVM_LIBC_MACROS_DOS_SIGNAL_MACROS_H
