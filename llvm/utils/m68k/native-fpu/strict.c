typedef union { double f; unsigned long long u; } D;
static volatile D maximum = { .u = 0x7fefffffffffffffULL };
static volatile D negative = { .u = 0xbff0000000000000ULL };

void add_unused(double a, double b);
void sqrt_unused(double a);
void both_unused(double a, double b);

int main(void) {
  unsigned status = 0;
  __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(status) : "memory");
  add_unused(maximum.f, maximum.f);
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) :: "memory");
  if (!(status & 64)) return 1;
  status = 0;
  __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(status) : "memory");
  sqrt_unused(negative.f);
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) :: "memory");
  if (!(status & 128)) return 2;
  status = 0;
  __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(status) : "memory");
  both_unused(maximum.f, negative.f);
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) :: "memory");
  if ((status & (64 | 128)) != (64 | 128)) return 3;
  return 0;
}
