/*
 * SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
 *
 * DJGPP provides the POSIX-style APIs used by LLVM Support, but its headers
 * hide them when GCC defines __STRICT_ANSI__ for LLVM's -std=c++17 builds.
 * Expose those declarations before source headers are parsed, then restore the
 * language-mode macro so the translation unit remains in strict C++ mode.
 */
#if defined(__DJGPP__)
#if defined(__STRICT_ANSI__)
#define LLVM_DJGPP_RESTORE_STRICT_ANSI
#undef __STRICT_ANSI__
#endif

#include <sys/types.h>
#include <sys/stat.h>
#include <sys/statvfs.h>
#include <sys/time.h>
#include <sys/wait.h>
#include <fcntl.h>
#include <unistd.h>
#include <string.h>
#include <limits.h>
#include <stdlib.h>
#include <signal.h>
#include <dirent.h>
#include <pwd.h>
#include <crt0.h>
#include <dlfcn.h>
#include <sys/mman.h>

#if defined(LLVM_DJGPP_RESTORE_STRICT_ANSI)
#define __STRICT_ANSI__ 1
#undef LLVM_DJGPP_RESTORE_STRICT_ANSI
#endif
#endif
