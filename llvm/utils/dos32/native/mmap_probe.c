// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <errno.h>
#include <stdint.h>
#include <stdio.h>
#include <sys/mman.h>
#include <unistd.h>

enum { PageSize = 4096 };

extern unsigned __llvm_libc_dos_get_ds(void);
extern int __llvm_libc_dos_dpmi_get_segment_base(unsigned, uint32_t *);

static void *allocate(size_t size) {
  return mmap(0, size, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1,
              0);
}

int main(int argc, char **argv) {
  if (sysconf(_SC_PAGESIZE) != PageSize || sysconf(_SC_PAGE_SIZE) != PageSize ||
      sysconf(-1) != -1 || errno != EINVAL)
    return 9;
  volatile unsigned char *pages = allocate(3 * PageSize);
  if (pages == MAP_FAILED || ((uintptr_t)pages & (PageSize - 1))) {
    printf("DOS32 MMAP allocation failed (errno %d)\n", errno);
    return 10;
  }
  for (size_t i = 0; i < 3 * PageSize; ++i)
    if (pages[i])
      return 11;
  pages[0] = 0x5a;
  pages[2 * PageSize] = 0xa5;
  if (mprotect((void *)(pages + PageSize), PageSize, PROT_NONE) != 0)
    return 12;
  if (pages[0] != 0x5a || pages[2 * PageSize] != 0xa5)
    return 13;
  if (argc > 1) {
    uint32_t base;
    if (__llvm_libc_dos_dpmi_get_segment_base(__llvm_libc_dos_get_ds(), &base))
      return 22;
    printf("DOS32 MMAP GUARD LINEAR %08lx\n",
           (unsigned long)(base + (uintptr_t)pages + PageSize));
    if (argv[1][0] == 'w') {
      puts("DOS32 MMAP BEFORE GUARD WRITE");
      fflush(stdout);
      pages[PageSize] = 1;
    } else {
      puts("DOS32 MMAP BEFORE GUARD READ");
      fflush(stdout);
      const unsigned char value = pages[PageSize];
      puts("DOS32 MMAP GUARD READ SUCCEEDED");
      return value ? 14 : 15;
    }
    puts("DOS32 MMAP GUARD WRITE SUCCEEDED");
    return 16;
  }
  if (mprotect((void *)pages, PageSize, PROT_NONE) != -1 || errno != ENOTSUP ||
      pages[0] != 0x5a)
    return 17;
  if (mprotect((void *)(pages + PageSize), PageSize, PROT_READ | PROT_WRITE) !=
          0 ||
      pages[PageSize])
    return 18;
  pages[PageSize] = 0xb3;
  if (munmap((void *)(pages + PageSize), PageSize) != 0 || pages[0] != 0x5a ||
      pages[2 * PageSize] != 0xa5)
    return 19;
  volatile unsigned char *reused = allocate(PageSize);
  if (reused != pages + PageSize || reused[0])
    return 20;
  if (munmap((void *)pages, 3 * PageSize) != 0 || allocate(0) != MAP_FAILED ||
      errno != EINVAL ||
      mmap(0, PageSize, PROT_READ, MAP_SHARED, 0, 0) != MAP_FAILED ||
      errno != ENOTSUP)
    return 21;
  puts("DOS32 MMAP PASS");
  return 37;
}
