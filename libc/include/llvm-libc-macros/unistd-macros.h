#ifndef LLVM_LIBC_MACROS_UNISTD_MACROS_H
#define LLVM_LIBC_MACROS_UNISTD_MACROS_H

#ifdef __linux__
#include "linux/unistd-macros.h"
#elif defined(LIBC_TARGET_OS_IS_DOS32) ||                                     \
    (defined(__MSDOS__) && defined(__i386__) && !defined(__ia16__) &&          \
     !defined(__DJGPP__))
#define _SC_PAGESIZE 30
#define _SC_PAGE_SIZE _SC_PAGESIZE
#endif

#define STDIN_FILENO 0
#define STDOUT_FILENO 1
#define STDERR_FILENO 2

#endif // LLVM_LIBC_MACROS_UNISTD_MACROS_H
