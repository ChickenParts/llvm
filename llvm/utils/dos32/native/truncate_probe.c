// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <errno.h>
#include <fcntl.h>
#include <io.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

static int size_is(int fd, off_t expected) {
  struct stat status;
  return fstat(fd, &status) == 0 && status.st_size == expected;
}

static int all_zero(const char *buffer, size_t size) {
  for (size_t i = 0; i < size; ++i)
    if (buffer[i] != '\0')
      return 0;
  return 1;
}

static int failure(int code) {
  printf("DOS32 truncate probe failure %d, errno %d\n", code, errno);
  return code;
}

int main(void) {
  const char *path = "TRUNC.TMP";
  char buffer[16];
  int fd = open(path, O_RDWR | O_CREAT | O_TRUNC | O_BINARY, 0600);
  if (fd < 0 || write(fd, "abcdefghij", 10) != 10 ||
      setmode(fd, O_TEXT) < 0 || lseek(fd, 0, SEEK_SET) != 0 ||
      read(fd, buffer, 3) != 3 || memcmp(buffer, "abc", 3) != 0)
    return failure(1);

  // A duplicate shares the kernel offset and read-ahead buffer. Shrinking via
  // the duplicate must discard cached bytes past the new EOF and preserve the
  // caller's logical position rather than the raw read-ahead position.
  int alias = dup(fd);
  if (alias < 0 || ftruncate(alias, 4) != 0 || !size_is(fd, 4) ||
      lseek(fd, 0, SEEK_CUR) != 3 || read(fd, buffer, sizeof(buffer)) != 1 ||
      buffer[0] != 'd' || lseek(alias, 0, SEEK_CUR) != 4)
    return failure(2);

  if (ftruncate(fd, 8) != 0 || !size_is(alias, 8) ||
      lseek(alias, 0, SEEK_CUR) != 4 || read(alias, buffer, 4) != 4 ||
      !all_zero(buffer, 4))
    return failure(3);

  if (close(alias) || close(fd))
    return failure(40);

  // Resizing an O_APPEND descriptor must use the requested file size. A
  // public zero-byte write remains a no-op even in append mode.
  int append_fd = open(path, O_RDWR | O_APPEND | O_BINARY);
  if (append_fd < 0 || lseek(append_fd, 2, SEEK_SET) != 2 ||
      write(append_fd, "x", 0) != 0 || !size_is(append_fd, 8) ||
      lseek(append_fd, 0, SEEK_CUR) != 2 || ftruncate(append_fd, 3) != 0 ||
      !size_is(append_fd, 3) || lseek(append_fd, 0, SEEK_CUR) != 2 ||
      ftruncate(append_fd, 6) != 0 || !size_is(append_fd, 6) ||
      lseek(append_fd, 0, SEEK_CUR) != 2)
    return failure(4);
  if (lseek(append_fd, 0, SEEK_SET) != 0 ||
      read(append_fd, buffer, 6) != 6 || memcmp(buffer, "abc\0\0\0", 6) != 0)
    return failure(5);
  if (write(append_fd, "Z", 1) != 1 || !size_is(append_fd, 7) ||
      lseek(append_fd, 0, SEEK_CUR) != 7)
    return failure(23);

  if (close(append_fd))
    return failure(41);

  // DOS file positions are 32-bit unsigned even though off_t is wider. Keep
  // a current position above INT32_MAX across a successful resize and errors.
  int high_offset_fd = open(path, O_RDWR | O_BINARY);
  const off_t high_offset = (off_t)INT32_MAX + 1;
  const off_t first_unrepresentable = (off_t)UINT32_MAX + 1;
  if (high_offset_fd < 0 || lseek(high_offset_fd, INT32_MAX, SEEK_SET) != INT32_MAX ||
      lseek(high_offset_fd, 1, SEEK_CUR) != high_offset ||
      ftruncate(high_offset_fd, 2) != 0 ||
      lseek(high_offset_fd, 0, SEEK_CUR) != high_offset ||
      !size_is(high_offset_fd, 2))
    return failure(6);

  errno = 0;
  if (ftruncate(high_offset_fd, -1) != -1 || errno != EINVAL ||
      lseek(high_offset_fd, 0, SEEK_CUR) != high_offset ||
      !size_is(high_offset_fd, 2))
    return failure(7);
  errno = 0;
  if (ftruncate(high_offset_fd, first_unrepresentable) != -1 ||
      errno != EFBIG || lseek(high_offset_fd, 0, SEEK_CUR) != high_offset ||
      !size_is(high_offset_fd, 2))
    return failure(8);
  errno = 0;
  if (truncate(path, -1) != -1 || errno != EINVAL || !size_is(high_offset_fd, 2))
    return failure(9);
  errno = 0;
  if (truncate(path, first_unrepresentable) != -1 || errno != EFBIG ||
      !size_is(high_offset_fd, 2))
    return failure(10);

  int readonly_fd = open(path, O_RDONLY | O_BINARY);
  if (readonly_fd < 0 || lseek(readonly_fd, 1, SEEK_SET) != 1)
    return failure(11);
  errno = 0;
  if (ftruncate(readonly_fd, 0) != -1 || errno != EBADF ||
      lseek(readonly_fd, 0, SEEK_CUR) != 1)
    return failure(12);

  int pipefd[2];
  if (pipe(pipefd) != 0)
    return failure(13);
  errno = 0;
  if (ftruncate(pipefd[0], 0) != -1 || errno != ESPIPE)
    return failure(14);
  errno = 0;
  if (ftruncate(pipefd[1], 0) != -1 || errno != ESPIPE)
    return failure(15);
  if (close(pipefd[0]) != 0 || close(pipefd[1]) != 0)
    return failure(16);

  int device_fd = open("NUL", O_RDWR | O_BINARY);
  if (device_fd < 0)
    return failure(17);
  errno = 0;
  if (ftruncate(device_fd, 0) != -1 || errno != ESPIPE || close(device_fd) != 0)
    return failure(18);

  errno = 0;
  if (ftruncate(-1, 0) != -1 || errno != EBADF)
    return failure(19);
  errno = 0;
  if (truncate("MISSING.TMP", 0) != -1 || errno != ENOENT)
    return failure(20);
  struct stat path_status;
  if (truncate(path, 1) != 0 || stat(path, &path_status) != 0 ||
      path_status.st_size != 1 ||
      lseek(high_offset_fd, 0, SEEK_CUR) != high_offset)
    return failure(21);

  if (close(readonly_fd) != 0 || close(high_offset_fd) != 0 ||
      unlink(path) != 0)
    return failure(22);

  puts("DOS32 TRUNCATE PASS");
  return 37;
}
