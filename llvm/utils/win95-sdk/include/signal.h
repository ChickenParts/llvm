// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#ifndef __WIN95_SDK_SIGNAL_H
#define __WIN95_SDK_SIGNAL_H
#define SIGINT 2
#define SIGILL 4
#define SIGFPE 8
#define SIGSEGV 11
#define SIGTERM 15
#define SIGBREAK 21
#define SIGABRT 22
#define NSIG 23
typedef int sig_atomic_t;
typedef void(__cdecl *__win95_signal_handler)(int);
#define SIG_DFL ((__win95_signal_handler)0)
#define SIG_IGN ((__win95_signal_handler)1)
#define SIG_ERR ((__win95_signal_handler) - 1)
#ifdef __cplusplus
extern "C" {
#endif
__declspec(dllimport) __win95_signal_handler __cdecl
signal(int number, __win95_signal_handler handler);
__declspec(dllimport) int __cdecl raise(int number);
#ifdef __cplusplus
}
#endif
#endif
