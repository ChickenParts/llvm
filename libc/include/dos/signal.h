// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#ifndef LLVM_LIBC_DOS_SIGNAL_H
#define LLVM_LIBC_DOS_SIGNAL_H

#include "__llvm-libc-common.h"
#include "llvm-libc-macros/signal-macros.h"
#include "llvm-libc-types/sig_atomic_t.h"

#ifdef __cplusplus
extern "C" {
#endif

void (*signal(int, void (*)(int)))(int);
int raise(int);

#ifdef __cplusplus
} // extern "C"
#endif

#endif // LLVM_LIBC_DOS_SIGNAL_H
