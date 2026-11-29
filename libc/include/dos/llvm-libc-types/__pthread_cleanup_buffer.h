// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#ifndef LLVM_LIBC_TYPES___PTHREAD_CLEANUP_BUFFER_H
#define LLVM_LIBC_TYPES___PTHREAD_CLEANUP_BUFFER_H
typedef struct __pthread_cleanup_buffer {
  void (*__routine)(void *);
  void *__argument;
  struct __pthread_cleanup_buffer *__previous;
} __pthread_cleanup_buffer;
#endif // LLVM_LIBC_TYPES___PTHREAD_CLEANUP_BUFFER_H
