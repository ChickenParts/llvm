/* Authored fixture for bounded APIs whose original provider closure can link. */
#include <sys/file.h>
extern char **environ;
extern char *getenv(const char *);
extern int mkstemp(char *), close(int), unlink(const char *);
extern int write(int, const void *, int);
extern int read(int, void *, int);
extern long lseek(int, long, int), random(void);
extern void srandom(int);
extern char *initstate(unsigned int, char *, int), *setstate(char *);

static int equal(const char *a, const char *b) {
  if (!a || !b) return a == b;
  while (*a && *a == *b) { ++a; ++b; }
  return *a == *b;
}

int main(void) {
  char **saved = environ;
  char a[] = "A=one", ab[] = "AB=two", e[] = "EMPTY=";
  char *environment[] = {a, ab, e, 0};
  char template1[] = "/private/tmp/gen217-XXXXXX";
  char template2[] = "/private/tmp/gen217-XXXXXX";
  char buffer[4], *previous;
  unsigned long state[2], expected;
  long sequence[32];
  unsigned int i;
  int first = -1, second = -1, result = 0, cleanup_failed = 0, environment_ok;
  static const char pass[] = "NEXT-DEFAULTS-GEN-BOUNDED-PASS\n";

  environ = environment;
  environment_ok = equal(getenv("A"), "one") && equal(getenv("AB"), "two") &&
      equal(getenv("EMPTY"), "") && !getenv("ABSENT") && !getenv("ABC");
  environ = saved;
  if (!environment_ok) return 1;
  srandom(12345);
  for (i = 0; i < 32; ++i) {
    sequence[i] = random();
    if (sequence[i] < 0 || (unsigned long)sequence[i] > 0x7fffffffUL)
      return 2;
  }
  srandom(12345);
  for (i = 0; i < 32; ++i) if (random() != sequence[i]) return 3;
  previous = initstate(123, (char *)state, sizeof(state));
  if (!previous) return 4;
  expected = 123;
  for (i = 0; i < 32; ++i) {
    expected = (expected * 1103515245UL + 12345UL) & 0x7fffffffUL;
    if ((unsigned long)random() != expected) {
      setstate(previous);
      return 5;
    }
  }
  if (setstate(previous) != (char *)state) return 6;
  first = mkstemp(template1);
  if (first < 0) { result = 7; goto cleanup; }
  second = mkstemp(template2);
  if (second < 0 || equal(template1, template2)) { result = 7; goto cleanup; }
  if (write(first, "one", 3) != 3 || write(second, "two", 3) != 3 ||
      lseek(first, 0L, L_SET) || read(first, buffer, 3) != 3 ||
      buffer[0] != 'o' || buffer[1] != 'n' || buffer[2] != 'e') {
    result = 8;
    goto cleanup;
  }
cleanup:
  if (first >= 0) {
    if (close(first)) cleanup_failed = 1;
    if (unlink(template1)) cleanup_failed = 1;
  }
  if (second >= 0) {
    if (close(second)) cleanup_failed = 1;
    if (unlink(template2)) cleanup_failed = 1;
  }
  if (result) return result;
  if (cleanup_failed) return 9;
  return write(1, pass, sizeof(pass) - 1) == sizeof(pass) - 1 ? 0 : 10;
}
