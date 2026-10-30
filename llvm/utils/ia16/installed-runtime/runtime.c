#include <unistd.h>

static volatile unsigned long long numerator = 0x123456789ULL;
static volatile unsigned long long denominator = 17;
static volatile double value = 1.5;
static _Thread_local unsigned tls = 23;
static unsigned initialized;
static int add_three(int x) { return x + 3; }
static int (*volatile callback)(int) = add_three;

__attribute__((constructor)) static void initialize(void) { initialized = 42; }

int main(void) {
  static const char pass[] = "PASS installed 276\n";
  static const char fail[] = "FAIL installed 276\n";
  int okay = initialized == 42 && callback(39) == 42 && tls == 23 &&
             numerator / denominator == 0x11223344ULL && value * 2.0 == 3.0;
  (void)write(1, okay ? pass : fail, okay ? sizeof(pass) - 1 : sizeof(fail) - 1);
  return okay ? 0 : 23;
}
