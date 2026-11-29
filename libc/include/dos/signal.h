// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#ifndef LLVM_LIBC_DOS_SIGNAL_H
#define LLVM_LIBC_DOS_SIGNAL_H

#include "__llvm-libc-common.h"
#include "llvm-libc-macros/signal-macros.h"
#include "llvm-libc-types/pid_t.h"
#include "llvm-libc-types/sig_atomic_t.h"
#include "llvm-libc-types/sigset_t.h"
#include "llvm-libc-types/struct_sigaction.h"

#ifdef __cplusplus
extern "C" {
#endif

void (*signal(int, void (*)(int)))(int);
int raise(int);
int kill(pid_t, int);
int sigaction(int, const struct sigaction *__restrict,
              struct sigaction *__restrict);
int sigprocmask(int, const sigset_t *__restrict, sigset_t *__restrict);
int sigemptyset(sigset_t *) __NOEXCEPT;
int sigfillset(sigset_t *) __NOEXCEPT;
int sigaddset(sigset_t *, int) __NOEXCEPT;
int sigdelset(sigset_t *, int) __NOEXCEPT;
int sigismember(const sigset_t *, int) __NOEXCEPT;
#ifdef __cplusplus
} // extern "C"
#endif

#endif // LLVM_LIBC_DOS_SIGNAL_H
