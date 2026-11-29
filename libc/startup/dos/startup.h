// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#ifndef LLVM_LIBC_STARTUP_DOS_STARTUP_H
#define LLVM_LIBC_STARTUP_DOS_STARTUP_H

#define DOS32_PAYLOAD_MAGIC 0x32334f44
#define DOS32_PAGE_SIZE 4096
#define DOS32_MMAP_SIZE (16 * 1024 * 1024)
#define DOS32_TRANSFER_SIZE 4096
#define DOS32_PSP_TAIL_SIZE 128

#ifdef __cplusplus
extern "C" unsigned __llvm_libc_dos_page_size();
#endif

#endif
