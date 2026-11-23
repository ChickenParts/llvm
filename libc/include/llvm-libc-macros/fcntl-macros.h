#ifndef LLVM_LIBC_MACROS_FCNTL_MACROS_H
#define LLVM_LIBC_MACROS_FCNTL_MACROS_H

#ifdef __linux__
#include "linux/fcntl-macros.h"
#elif defined(__MSDOS__) && defined(__i386__) && !defined(__ia16__) &&         \
    !defined(__DJGPP__)
#include "dos/fcntl-macros.h"
#endif

#endif // LLVM_LIBC_MACROS_FCNTL_MACROS_H
