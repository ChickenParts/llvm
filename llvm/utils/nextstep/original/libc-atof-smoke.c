/* Authored acceptance fixture; archived libc sources and headers are unchanged.
 * Parenthesized atof selects the exported function, bypassing stdlib.h's macro.
 * Compare binary64 words, avoiding printf floating conversion and float math.
 */
#include <libc.h>
#include <errno.h>

typedef char double_is_binary64[(sizeof(double) == 8) ? 1 : -1];
typedef char word_is_32_bits[(sizeof(unsigned int) == 4) ? 1 : -1];

static int emit(const char *text) {
  int length = strlen(text);
  return write(1, text, length) == length;
}

static int hexword(unsigned int value) {
  static const char digits[] = "0123456789abcdef";
  char bytes[8];
  unsigned int i;
  for (i = 0; i < 8; ++i)
    bytes[i] = digits[(value >> ((7 - i) * 4)) & 15];
  return write(1, bytes, 8) == 8;
}

static int check(const char *name, const char *input, unsigned int high,
                 unsigned int low, int expected_errno) {
  union {
    double value;
    unsigned int words[2];
  } actual;
  int saved_errno, numeric_ok, output_ok;
  errno = 0;
  actual.value = (atof)(input);
  saved_errno = errno;
  numeric_ok = actual.words[0] == high && actual.words[1] == low &&
               saved_errno == expected_errno;
  output_ok = emit(name);
  output_ok &= emit(" bits=");
  output_ok &= hexword(actual.words[0]);
  output_ok &= hexword(actual.words[1]);
  output_ok &= emit(" errno=");
  output_ok &= hexword((unsigned int)saved_errno);
  output_ok &= emit(numeric_ok ? " PASS\n" : " FAIL\n");
  return numeric_ok && output_ok;
}

int main(int argc, char **argv) {
  int ok = 1;
  if (argc == 2 && !strcmp(argv[1], "overflow")) {
    /* Separate negative controls: execute and report both signs independently.
     * #254 tracks the original source's reversed infinity sign selection. */
    ok &= check("OVERFLOW-POSITIVE", "1e1000", 0x7ff00000U, 0, ERANGE);
    ok &= check("OVERFLOW-NEGATIVE", "-1e1000", 0xfff00000U, 0, ERANGE);
    ok &= emit(ok ? "ATOF-OVERFLOW-PASS\n" : "ATOF-OVERFLOW-FAIL\n");
    return ok ? 0 : 32;
  }
  if (argc != 1)
    return 64;

  ok &= check("ZERO", "0", 0, 0, 0);
  ok &= check("NEGATIVE-ZERO", "-0", 0x80000000U, 0, 0);
  ok &= check("ONE", "1", 0x3ff00000U, 0, 0);
  ok &= check("NEGATIVE-INTEGER", " \t-16 ", 0xc0300000U, 0, 0);
  ok &= check("INTEGER", "256", 0x40700000U, 0, 0);
  ok &= check("HALF", "0.5", 0x3fe00000U, 0, 0);
  ok &= check("LEADING-DECIMAL", ".125", 0x3fc00000U, 0, 0);
  ok &= check("FRACTION", "12.5", 0x40290000U, 0, 0);
  ok &= check("POSITIVE-EXPONENT", "1.25e2", 0x405f4000U, 0, 0);
  ok &= check("NEGATIVE-EXPONENT", "2.5e-1", 0x3fd00000U, 0, 0);
  ok &= check("INFINITY", "infinity", 0x7ff00000U, 0, 0);
  ok &= check("NEGATIVE-INFINITY", "-infinity", 0xfff00000U, 0, 0);
  ok &= emit(ok ? "ATOF-NORMAL-PASS\n" : "ATOF-NORMAL-FAIL\n");
  return ok ? 0 : 1;
}
