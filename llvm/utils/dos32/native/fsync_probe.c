// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#define REQUIRE(c, n)                                                          \
  do {                                                                         \
    if (!(c)) {                                                                \
      printf("FAIL %d errno=%d\n", (n), errno);                                \
      return (n);                                                              \
    }                                                                          \
  } while (0)

int main(void) {
  int fd = open("SYNC.DAT", O_CREAT | O_TRUNC | O_RDWR | O_BINARY, 0666);
  REQUIRE(fd >= 0, 1);
  REQUIRE(write(fd, "alpha\r\n", 7) == 7, 2);
  REQUIRE(fsync(fd) == 0, 3);
  REQUIRE(lseek(fd, 0, SEEK_CUR) == 7, 4);
  struct stat metadata;
  REQUIRE(stat("SYNC.DAT", &metadata) == 0 && metadata.st_size == 7, 24);
  int reader = open("SYNC.DAT", O_RDONLY | O_BINARY);
  REQUIRE(reader >= 0, 5);
  char bytes[16] = {0};
  REQUIRE(read(reader, bytes, sizeof(bytes)) == 7 &&
              !memcmp(bytes, "alpha\r\n", 7),
          6);
  REQUIRE(fsync(reader) == 0, 7);
  REQUIRE(close(reader) == 0, 8);
  REQUIRE(write(fd, "beta", 4) == 4, 9);
  REQUIRE(fdatasync(fd) == 0, 10);
  REQUIRE(lseek(fd, 0, SEEK_CUR) == 11, 11);
  REQUIRE(stat("SYNC.DAT", &metadata) == 0 && metadata.st_size == 11, 25);
  int alias = dup(fd);
  REQUIRE(alias >= 0 && fsync(alias) == 0, 12);
  REQUIRE(close(alias) == 0 && close(fd) == 0, 13);
  errno = 0;
  REQUIRE(fsync(-1) == -1 && errno == EBADF, 14);
  errno = 0;
  REQUIRE(fdatasync(fd) == -1 && errno == EBADF, 15);
  int p[2];
  REQUIRE(pipe(p) == 0, 16);
  errno = 0;
  REQUIRE(fsync(p[0]) == -1 && errno == EINVAL, 17);
  errno = 0;
  REQUIRE(fdatasync(p[1]) == -1 && errno == EINVAL, 18);
  REQUIRE(close(p[0]) == 0 && close(p[1]) == 0, 19);
  int nul = open("NUL", O_WRONLY | O_BINARY);
  REQUIRE(nul >= 0, 20);
  errno = 0;
  REQUIRE(fsync(nul) == -1 && errno == EINVAL, 21);
  errno = 0;
  REQUIRE(fdatasync(nul) == -1 && errno == EINVAL, 22);
  REQUIRE(close(nul) == 0, 23);
  int text = open("TEXT.DAT", O_CREAT | O_TRUNC | O_RDWR | O_TEXT, 0666);
  REQUIRE(text >= 0 && write(text, "x\n", 2) == 2 && fsync(text) == 0, 26);
  REQUIRE(close(text) == 0, 27);
  puts("DOS32 FSYNC PASS");
  return 37;
}
