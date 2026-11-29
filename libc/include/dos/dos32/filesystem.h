// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#ifndef LLVM_LIBC_DOS32_FILESYSTEM_H
#define LLVM_LIBC_DOS32_FILESYSTEM_H

#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

// Query the working directory of a DOS drive without selecting it. Drive 0
// is the active drive, and drives 1 through 26 are A through Z. The result
// includes the drive letter, colon, and root separator. Returns buffer on
// success or NULL and sets errno on failure.
char *dos32_getdcwd(unsigned drive, char *buffer, size_t size);

#ifdef __cplusplus
}
#endif

#endif // LLVM_LIBC_DOS32_FILESYSTEM_H
