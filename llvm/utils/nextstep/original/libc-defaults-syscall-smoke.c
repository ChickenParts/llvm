/* Authored acceptance fixture; all tested providers remain original sources. */
#include <sys/types.h>
#include <sys/stat.h>
#include <sys/file.h>
#include <errno.h>
#include "syscall.h"

extern int getuid(void), geteuid(void), getgid(void), getegid(void);
extern int syscall(int, ...);
extern int mkdir(const char *, int);
extern int open(const char *, int, ...), close(int);
extern int write(int, const void *, unsigned int);
extern int read(int, void *, unsigned int);
extern long lseek(int, long, int);
extern int fchmod(int, int), chown(const char *, int, int);
extern int flock(int, int), rename(const char *, const char *);
extern int unlink(const char *);
extern int sprintf(char *, const char *, ...);
extern unsigned int strlen(const char *);

int main(int argc, char **argv) {
  char original[128], renamed[128], buffer[8];
  int fd, second;
  struct {
    unsigned long before;
    struct stat value;
    unsigned long after;
  } status;
  static const char pass[] = "NEXT-DEFAULTS-SYSCALLS-PASS\n";

  if (argc != 2 || strlen(argv[1]) > 100)
    return 1;
  if (getuid() || geteuid() || getgid() || getegid())
    return 2;
  /* Distinguish the paired d0/d1 syscall results while retaining root privilege. */
  if (syscall(SYS_setregid, 101, 0, 0, 0, 0, 0) ||
      getgid() != 101 || getegid() != 0)
    return 3;
  if (syscall(SYS_setreuid, 102, 0, 0, 0, 0, 0) ||
      getuid() != 102 || geteuid() != 0)
    return 4;
  if (syscall(SYS_setreuid, 0, 0, 0, 0, 0, 0) ||
      syscall(SYS_setregid, 0, 0, 0, 0, 0, 0) ||
      getuid() || geteuid() || getgid() || getegid())
    return 5;

  status.before = 0x12345678UL;
  status.after = 0x87654321UL;
  if (mkdir(argv[1], 0700) || stat(argv[1], &status.value) ||
      (status.value.st_mode & S_IFMT) != S_IFDIR)
    return 6;
  errno = 0;
  if (mkdir(argv[1], 0700) != -1 || errno != EEXIST)
    return 7;
  sprintf(original, "%s/original", argv[1]);
  sprintf(renamed, "%s/renamed", argv[1]);
  fd = open(original, O_RDWR | O_CREAT | O_TRUNC, 0600);
  if (fd < 0 || write(fd, "abcdefg", 7) != 7)
    return 8;
  if (lseek(fd, 2L, L_SET) != 2 || read(fd, buffer, 3) != 3 ||
      buffer[0] != 'c' || buffer[1] != 'd' || buffer[2] != 'e')
    return 9;
  if (lseek(fd, -1L, L_XTND) != 6 || read(fd, buffer, 2) != 1 ||
      buffer[0] != 'g' || read(fd, buffer, 1) != 0)
    return 10;
  if (fchmod(fd, 0640) || chown(original, getuid(), getgid()) ||
      stat(original, &status.value) || status.value.st_size != 7 ||
      (status.value.st_mode & 0777) != 0640 ||
      status.value.st_uid != 0 || status.value.st_gid != 0)
    return 11;
  if (flock(fd, LOCK_EX | LOCK_NB))
    return 12;
  second = open(original, O_RDONLY);
  if (second < 0)
    return 13;
  errno = 0;
  if (flock(second, LOCK_EX | LOCK_NB) != -1 || errno != EWOULDBLOCK)
    return 14;
  if (flock(fd, LOCK_UN) || flock(second, LOCK_EX | LOCK_NB) ||
      flock(second, LOCK_UN) || close(second) || close(fd))
    return 15;
  if (rename(original, renamed))
    return 16;
  errno = 0;
  if (stat(original, &status.value) != -1 || errno != ENOENT)
    return 17;
  if (stat(renamed, &status.value) || status.value.st_size != 7 || unlink(renamed))
    return 18;
  errno = 0;
  if (stat(renamed, &status.value) != -1 || errno != ENOENT)
    return 19;
  errno = 0;
  if (unlink(renamed) != -1 || errno != ENOENT)
    return 20;
  errno = 0;
  if (chown(renamed, 0, 0) != -1 || errno != ENOENT)
    return 21;
  errno = 0;
  if (fchmod(-1, 0600) != -1 || errno != EBADF)
    return 22;
  errno = 0;
  if (flock(-1, LOCK_EX) != -1 || errno != EBADF)
    return 23;
  errno = 0;
  if (read(-1, buffer, 1) != -1 || errno != EBADF)
    return 24;
  errno = 0;
  if (lseek(-1, 0L, L_SET) != -1 || errno != EBADF)
    return 25;
  if (status.before != 0x12345678UL || status.after != 0x87654321UL)
    return 26;
  return write(1, pass, sizeof(pass) - 1) == sizeof(pass) - 1 ? 0 : 27;
}
