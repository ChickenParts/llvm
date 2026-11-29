// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <errno.h>
#include <stdint.h>
#include <stdio.h>
#include <sys/mman.h>

#ifndef ARENA_MB
#error Define ARENA_MB to the requested mmap reserve in MB.
#endif
#define PAGE 4096U
#define MB (1024U * 1024U)
#define ARENA (ARENA_MB * MB)
static void *alloc(size_t size, int prot) {
  return mmap(0, size, prot, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
}
int main(void) {
  if (alloc(ARENA + PAGE, PROT_NONE) != MAP_FAILED || errno != ENOMEM)
    return 1;
  unsigned char *chunks[ARENA_MB];
  for (unsigned i = 0; i < ARENA_MB; ++i) {
    chunks[i] = alloc(MB, PROT_NONE);
    if (chunks[i] == MAP_FAILED || (i && chunks[i] != chunks[0] + i * MB))
      return 2;
  }
  if (alloc(PAGE, PROT_NONE) != MAP_FAILED || errno != ENOMEM)
    return 3;
  unsigned char *last = chunks[ARENA_MB - 1] + MB - PAGE;
  if (mprotect(last, PAGE, PROT_READ | PROT_WRITE) || last[0] || last[PAGE - 1])
    return 4;
  last[0] = 0x5a;
  if (mprotect(last, PAGE, PROT_NONE) != -1 || errno != ENOTSUP ||
      last[0] != 0x5a)
    return 5;
  if (munmap(last, PAGE) || alloc(PAGE, PROT_READ | PROT_WRITE) != last ||
      last[0])
    return 6;
  for (unsigned i = 0; i < ARENA_MB; i += 2)
    if (munmap(chunks[i], MB))
      return 7;
  if (alloc(2 * MB, PROT_NONE) != MAP_FAILED || errno != ENOMEM)
    return 8;
  if (munmap(chunks[1], MB))
    return 9;
  unsigned char *p = alloc(2 * MB, PROT_READ | PROT_WRITE);
  if (p != chunks[0] || p[0] || p[2 * MB - 1])
    return 10;
  p[0] = 0xa5;
  p[2 * MB - 1] = 0x5a;
  if (mprotect(p + PAGE, PAGE, PROT_NONE) ||
      mprotect(p + PAGE, PAGE, PROT_READ | PROT_WRITE) || p[PAGE] ||
      p[0] != 0xa5 || p[2 * MB - 1] != 0x5a)
    return 11;
  if (munmap(p + PAGE, PAGE) ||
      alloc(PAGE, PROT_READ | PROT_WRITE) != p + PAGE || p[PAGE] ||
      p[0] != 0xa5 || p[2 * MB - 1] != 0x5a)
    return 12;
  printf("DOS32 MMAP SIZE PASS %u MB\n", ARENA_MB);
  return 0;
}
