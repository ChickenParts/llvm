// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#ifndef __WIN95_SDK_SYS_TYPES_H
#define __WIN95_SDK_SYS_TYPES_H
#include <stddef.h>
typedef __PTRDIFF_TYPE__ ssize_t;
typedef long _off_t;
typedef _off_t off_t;
typedef unsigned int _dev_t;
typedef unsigned short _ino_t;
typedef _dev_t dev_t;
typedef _ino_t ino_t;
typedef unsigned short mode_t;
#endif
