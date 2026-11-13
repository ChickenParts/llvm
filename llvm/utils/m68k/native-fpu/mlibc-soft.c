#include <fenv.h>
extern double sin(double), cos(double), sqrt(double);
extern double strtod(const char *, char **);
extern int snprintf(char *, unsigned, const char *, ...);
typedef union { double f; unsigned long long u; } D;
static volatile D zero = { .u = 0 }, four = { .u = 0x4010000000000000ULL };
int main(void) {
  struct { unsigned before; fenv_t env; unsigned after; } state = {0x13579bdfU, {0}, 0x2468ace0U};
  if (sizeof(fenv_t) != 12 || fegetenv(&state.env)) return 1;
  if (state.before != 0x13579bdfU || state.after != 0x2468ace0U) return 2;
  if (fesetround(FE_TONEAREST) || fegetround() != FE_TONEAREST) return 3;
  if (!fesetround(0x30) || fegetround() != FE_TONEAREST) return 4;
  if (fesetenv(&state.env)) return 5;
  D d;
  d.f = sin(zero.f); if (d.u != 0) return 6;
  d.f = cos(zero.f); if (d.u != 0x3ff0000000000000ULL) return 7;
  d.f = sqrt(four.f); if (d.u != 0x4000000000000000ULL) return 8;
  char *end;
  d.f = strtod("1.5", &end); if (d.u != 0x3ff8000000000000ULL || *end) return 9;
  char buf[16];
  if (snprintf(buf, sizeof(buf), "%.1f", d.f) != 3 ||
      buf[0] != '1' || buf[1] != '.' || buf[2] != '5' || buf[3]) return 10;
  return 0;
}
