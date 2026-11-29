// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#ifndef LLVM_LIBC_MACROS_DOS_FCNTL_MACROS_H
#define LLVM_LIBC_MACROS_DOS_FCNTL_MACROS_H

#define O_RDONLY 0
#define O_WRONLY 1
#define O_RDWR 2
#define O_ACCMODE 3
#define O_CREAT 0x0100
#define O_EXCL 0x0200
#define O_TRUNC 0x0400
#define O_APPEND 0x0800
#define O_NONBLOCK 0x1000
#define O_NDELAY O_NONBLOCK
#define O_TEXT 0x4000
#define O_BINARY 0x8000
#define O_CLOEXEC 0x10000

#define F_GETFD 1
#define F_SETFD 2
#define F_GETFL 3
#define F_SETFL 4

#define FD_CLOEXEC 1

#endif // LLVM_LIBC_MACROS_DOS_FCNTL_MACROS_H
