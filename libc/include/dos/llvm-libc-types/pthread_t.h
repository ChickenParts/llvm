// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exceptions

#ifndef LLVM_LIBC_TYPES_PTHREAD_T_H
#define LLVM_LIBC_TYPES_PTHREAD_T_H

#include "../__llvm-libc-common.h"

// DOS32 scheduler ids are generation-tagged 32-bit scalar values.
typedef __UINT32_TYPE__ pthread_t;

#endif // LLVM_LIBC_TYPES_PTHREAD_T_H
