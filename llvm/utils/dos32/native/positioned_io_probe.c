// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <errno.h>
#include <fcntl.h>
#include <io.h>
#include <signal.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>
#ifdef TEST_PTHREAD
#include <dos32/thread_runtime.h>
#include <pthread.h>
static int thread_fd;
static int thread_failure;
static void *reader(void *unused) {
  (void)unused;
  for (int i = 0; i < 40; ++i) {
    char c;
    if (pread(thread_fd, &c, 1, 0) != 1 || c != 'X' ||
        lseek(thread_fd, 0, SEEK_CUR) != 2)
      thread_failure = 1;
    dos32_thread_yield();
  }
  return NULL;
}
#endif
extern volatile int __llvm_libc_dos_pending_signal;
static int signal_fd;
static volatile int signal_seen;
static void on_signal(int number) {
  if (number == SIGINT && lseek(signal_fd, 0, SEEK_CUR) == 2)
    signal_seen = 1;
}
int main(void) {
  char b[8] = {0};
  int fd = open("POSIO.TXT", O_CREAT | O_TRUNC | O_RDWR, 0666);
  if (fd < 0 || write(fd, "abcdef", 6) != 6 || lseek(fd, 2, SEEK_SET) != 2)
    return 1;
  int copy = dup(fd);
  if (copy < 0 || pread(fd, b, 2, 4) != 2 || memcmp(b, "ef", 2) ||
      lseek(copy, 0, SEEK_CUR) != 2)
    return 2;
  signal_fd = fd;
  if (signal(SIGINT, on_signal) == SIG_ERR)
    return 24;
  __llvm_libc_dos_pending_signal = 1;
  if (pread(fd, b, 1, 0) != 1 || !signal_seen)
    return 25;
  if (pwrite(copy, "XY", 2, 0) != 2 || lseek(fd, 0, SEEK_CUR) != 2 ||
      read(fd, b, 2) != 2 || memcmp(b, "cd", 2))
    return 3;
#ifdef TEST_PTHREAD
  if (lseek(fd, 2, SEEK_SET) != 2)
    return 26;
  thread_fd = fd;
  pthread_t thread;
  if (pthread_create(&thread, NULL, reader, NULL))
    return 27;
  for (int i = 0; i < 40; ++i) {
    if (pread(copy, b, 1, 1) != 1 || b[0] != 'Y' ||
        lseek(copy, 0, SEEK_CUR) != 2)
      return 28;
    dos32_thread_yield();
  }
  if (pthread_join(thread, NULL) || thread_failure)
    return 29;
#endif
  if (lseek(fd, 0, SEEK_SET) != 0 || read(fd, b, 6) != 6 ||
      memcmp(b, "XYcdef", 6))
    return 4;
  errno = 0;
  if (pread(fd, b, 1, -1) != -1 || errno != EINVAL ||
      lseek(fd, 0, SEEK_CUR) != 6)
    return 10;
  if (lseek(fd, 0, SEEK_SET) || setmode(fd, O_TEXT) < 0 ||
      read(fd, b, 1) != 1 || b[0] != 'X')
    return 11;
  if (pwrite(copy, "Z", 1, 2) != 1 || read(fd, b, 3) != 3 ||
      memcmp(b, "YZd", 3))
    return 12;
  if (pread(fd, b, 2, 4) != 2 || memcmp(b, "ef", 2) || read(fd, b, 2) != 2 ||
      memcmp(b, "ef", 2))
    return 13;
  if (setmode(fd, O_BINARY) < 0 || lseek(fd, 0, SEEK_SET) ||
      write(fd, "A\r\nB\032Q", 6) != 6 || setmode(fd, O_TEXT) < 0)
    return 14;
  if (pread(fd, b, 5, 0) != 3 || memcmp(b, "A\nB", 3) ||
      lseek(fd, 0, SEEK_CUR) != 6)
    return 15;
  if (pwrite(fd, "W\n", 2, 0) != 2 || lseek(fd, 0, SEEK_CUR) != 6 ||
      setmode(fd, O_BINARY) < 0 || pread(fd, b, 3, 0) != 3 ||
      memcmp(b, "W\r\n", 3))
    return 30;
  int p[2];
  if (pipe(p))
    return 5;
  errno = 0;
  if (pread(p[0], b, 1, 0) != -1 || errno != ESPIPE)
    return 6;
  if (close(p[0]) || close(p[1]) || close(copy) || close(fd))
    return 7;
  fd = open("POSIO.TXT", O_RDWR | O_APPEND);
  if (fd < 0 || pwrite(fd, "!", 1, 1) != 1 || pread(fd, b, 3, 0) != 3 ||
      memcmp(b, "W!\n", 3) || close(fd))
    return 16;
  fd = open("NUL", O_RDONLY);
  errno = 0;
  if (fd < 0 || pread(fd, b, 1, 0) != -1 || errno != ESPIPE || close(fd))
    return 31;
  FILE *f = fopen("POSIO.TXT", "r");
  if (!f)
    return 8;
  int stream_fd = fileno(f);
  if (fgetc(f) != 'W' || freopen("POSIO2.TXT", "w+", f) != f ||
      fileno(f) != stream_fd || fputs("stream", f) == EOF || fflush(f) ||
      fseek(f, 0, SEEK_SET) || fgetc(f) != 's')
    return 8;
  int spare = open("POSIO.TXT", O_RDONLY);
  if (spare != stream_fd + 1 || close(spare))
    return 17;
  if (freopen(NULL, "r+", f) != f || fseek(f, 0, SEEK_SET) || fgetc(f) != 's' ||
      freopen(NULL, "a", f) != f || fputs("!", f) == EOF || fflush(f) ||
      fclose(f))
    return 18;
  fd = open("POSIO2.TXT", O_RDONLY);
  if (fd < 0 || pread(fd, b, 1, 6) != 1 || b[0] != '!' || close(fd))
    return 32;
  f = fopen("POSIO.TXT", "r");
  if (!f)
    return 19;
  stream_fd = fileno(f);
  if (freopen("NO-DIR\\MISSING.TXT", "r", f) != NULL)
    return 20;
  errno = 0;
  if (read(stream_fd, b, 1) != -1 || errno != EBADF || fclose(f))
    return 21;
  if (freopen("ERR.TXT", "w", stderr) != stderr ||
      fputs("error", stderr) == EOF || fclose(stderr))
    return 22;
  if (unlink("ERR.TXT"))
    return 23;
  if (unlink("POSIO.TXT") || unlink("POSIO2.TXT"))
    return 9;
  puts("DOS32 POSITIONED IO PASS");
  return 37;
}
