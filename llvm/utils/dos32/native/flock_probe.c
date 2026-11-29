// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <sys/file.h>
#include <unistd.h>
struct __attribute__((packed)) rm_regs {
  uint32_t edi, esi, ebp, reserved, ebx, edx, ecx, eax;
  uint16_t flags, es, ds, fs, gs, ip, cs, sp, ss;
};
static int raw_sentinel_lock(int fd) {
  struct rm_regs regs = {0};
  regs.eax = 0x5c00;
  regs.ebx = fd;
  regs.ecx = 0x8000;
  regs.edi = 1;
  unsigned function = 0x0300;
  unsigned char failed;
  struct rm_regs *frame = &regs;
  __asm__ volatile("int $0x31\n\tsetc %0"
                   : "=qm"(failed), "+a"(function), "+D"(frame)
                   : "b"(0x21), "c"(0)
                   : "cc", "memory");
  if (failed)
    return -1;
  return regs.flags & 1 ? (int)(regs.eax & 0xffff) : 0;
}
int main(void) {
  int fd = open("FLOCK.TXT", O_CREAT | O_TRUNC | O_RDWR, 0666);
  if (fd < 0)
    return 1;
  int dos_error = raw_sentinel_lock(fd);
  if (dos_error != 1)
    return 8;
  FILE *report = fopen("RAW.TXT", "w");
  if (!report || fprintf(report, "%d\n", dos_error) < 0 || fclose(report))
    return 9;
  errno = 0;
  if (flock(fd, LOCK_EX | LOCK_NB) != -1 || errno != ENOTSUP)
    return 2;
  errno = 0;
  if (flock(fd, LOCK_SH) != -1 || errno != ENOTSUP)
    return 3;
  errno = 0;
  if (flock(fd, LOCK_UN) != -1 || errno != ENOTSUP)
    return 4;
  errno = 0;
  if (flock(fd, LOCK_EX | LOCK_SH) != -1 || errno != EINVAL)
    return 5;
  errno = 0;
  if (flock(fd, LOCK_EX | 0x100) != -1 || errno != EINVAL)
    return 10;
  if (write(fd, "ok", 2) != 2 || lseek(fd, 0, SEEK_SET) != 0)
    return 11;
  char bytes[2];
  if (read(fd, bytes, 2) != 2 || bytes[0] != 'o' || bytes[1] != 'k')
    return 12;
  if (close(fd) || unlink("FLOCK.TXT"))
    return 6;
  errno = 0;
  if (flock(fd, LOCK_EX) != -1 || errno != EBADF)
    return 7;
  puts("DOS32 FLOCK PASS");
  return 37;
}
