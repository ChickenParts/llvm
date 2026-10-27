/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
/* Authored bootstrap diagnostic: exit status checks cached reads only.
 * Persisted bytes must be verified independently after a durable checkpoint. */
#include <stdio.h>
#include <stdlib.h>
#include <sys/types.h>
#include <sys/file.h>
#include <unistd.h>
#include <errno.h>
static char storage[49152];
static char result[12288];
int main(void) {
  int sizes[] = {260, 512, 1416, 8192, 10240};
  int offsets[] = {0, 512, 2048, 4096, 7680};
  char path[100], *base;
  int i, j, k, fd, count, n, got, mismatch, failures = 0;
  base = (char *)(((unsigned long)storage + 8191UL) & ~8191UL);
  printf("WRITE217 page=%d\n", getpagesize());
  for (i = 0; i < 30000; ++i) base[i] = (char)(i % 251 + 1);
  for (i = 0; i < 5; ++i) for (j = 0; j < 5; ++j) {
    n = sizes[i];
    sprintf(path, "/private/tmp/fsync217-%d-%d", i, j);
    fd = open(path, O_RDWR | O_CREAT | O_TRUNC, 0600);
    if (fd < 0) {printf("OPEN217 %d %d errno=%d\n", i, j, errno); ++failures; continue;}
    errno = 0;
    count = write(fd, base + offsets[j], n);
    printf("WRITE217 size=%d offset=%d returned=%d errno=%d\n", n, offsets[j], count, errno);
    lseek(fd, 0, 0);
    got = read(fd, result, n);
    mismatch = 0;
    for (k = 0; k < got; ++k) if (result[k] != base[offsets[j] + k]) ++mismatch;
    printf("READ217 got=%d mismatches=%d\n", got, mismatch);
    if (count != n || got != n || mismatch) ++failures;
    printf("SYNC217 result=%d\n", fsync(fd));
    close(fd);
  }
  printf("WRITE217 failures=%d\n", failures);
  fflush(stdout);
  fsync(1);
  return failures != 0;
}
