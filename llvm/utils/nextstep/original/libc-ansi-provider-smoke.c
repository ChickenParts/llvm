/* Authored acceptance fixture; source repair selection belongs to the profile. */
#include <errno.h>
#include <sys/time.h>
#include <sys/resource.h>
#include <sys/file.h>

extern void *memcpy(void *, const void *, unsigned int);
extern int strcmp(const char *, const char *);
extern int atoi(const char *);
extern int remove(const char *);
extern int access(const char *, int);
extern int getrusage(int, struct rusage *);
extern int open(const char *, int, ...);
extern int close(int);
extern int write(int, const void *, unsigned int);
extern int atexit(void (*)(void));

static void on_exit(void) {
  static const char marker[] = "NEXT-ANSI-PROVIDER-ATEXIT\n";
  write(1, marker, sizeof(marker) - 1);
}

int main(int argc, char **argv) {
  unsigned char source[96], destination[96];
  unsigned int source_offset, destination_offset, length, i;
  struct rusage usage;
  const char *path = "/private/tmp/next-ansi-provider-test";
  int descriptor;
  static const char success[] = "NEXT-ANSI-PROVIDERS-PASS\n";

  /* Exhaustive byte ordering, including NUL and a shared prefix. */
  if (argc > 1 && argv[1][0] == 'h') {
    unsigned int left, right, prefix;
    unsigned char a[3], b[3];
    int failed = 0;
    for (prefix = 0; prefix < 2; ++prefix)
      for (left = 0; left < 256; ++left)
        for (right = 0; right < 256; ++right) {
          int result;
          a[0] = b[0] = 'p';
          a[prefix] = (unsigned char)left;
          b[prefix] = (unsigned char)right;
          a[prefix + 1] = b[prefix + 1] = 0;
          result = strcmp((const char *)a, (const char *)b);
          if ((left < right && result >= 0) ||
              (left > right && result <= 0) ||
              (left == right && result != 0))
            failed = 1;
        }
    static const char pass[] = "NEXT-ANSI-HIGHBIT-PASS\n";
    static const char fail[] = "NEXT-ANSI-HIGHBIT-FAIL\n";
    if (!failed) {
      write(1, pass, sizeof(pass) - 1);
      return 0;
    }
    write(1, fail, sizeof(fail) - 1);
    return 23;
  }

  for (i = 0; i < sizeof(source); ++i)
    source[i] = (unsigned char)(i * 37 + 11);
  for (source_offset = 0; source_offset < 4; ++source_offset)
    for (destination_offset = 0; destination_offset < 4; ++destination_offset)
      for (length = 0; length <= 65; ++length) {
        for (i = 0; i < sizeof(destination); ++i)
          destination[i] = 0xa5;
        if (memcpy(destination + destination_offset, source + source_offset,
                   length) != destination + destination_offset)
          return 1;
        for (i = 0; i < sizeof(destination); ++i) {
          unsigned char expected =
              i >= destination_offset && i < destination_offset + length
                  ? source[source_offset + i - destination_offset]
                  : 0xa5;
          if (destination[i] != expected)
            return 2;
        }
      }
  if (strcmp("abc", "abc") || strcmp("", "") ||
      strcmp("abc", "abd") >= 0 || strcmp("abd", "abc") <= 0 ||
      strcmp("abc", "abcd") >= 0 || strcmp("abcd", "abc") <= 0)
    return 3;
  if (atoi("0") != 0 || atoi(" -123") != -123 || atoi("\t+73") != 73)
    return 4;

  descriptor = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0600);
  if (descriptor < 0)
    return 5;
  if (write(descriptor, "abc", 3) != 3 || close(descriptor))
    return 6;
  if (access(path, 0) || remove(path))
    return 7;
  errno = 0;
  if (access(path, 0) != -1 || errno != ENOENT)
    return 8;
  if (getrusage(RUSAGE_SELF, &usage) || usage.ru_utime.tv_sec < 0 ||
      usage.ru_stime.tv_sec < 0 || usage.ru_utime.tv_usec < 0 ||
      usage.ru_utime.tv_usec >= 1000000)
    return 9;
  if (argc > 1 && argv[1][0] == 'a') {
    static const char pass[] = "NEXT-ANSI-ATEXIT-RETURN-PASS\n";
    static const char fail[] = "NEXT-ANSI-ATEXIT-RETURN-FAIL\n";
    if (atexit(on_exit)) {
      write(1, fail, sizeof(fail) - 1);
      return 10;
    }
    write(1, pass, sizeof(pass) - 1);
    return 0;
  }
  return write(1, success, sizeof(success) - 1) == sizeof(success) - 1 ? 0 : 11;
}
