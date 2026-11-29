#include <stdint.h>
#include <string.h>
extern int copy64(const void *, void *);
extern uint32_t copy64_bits(const void *, void *);
int main(void) {
  _Alignas(8) unsigned char a[24] = {0}, b[24] = {0};
  uint64_t value = UINT64_C(0x7ff000000badc0de), out;
  uint32_t initial = 0x055a0010, status;
  memcpy(a + 1, &value, 8);
  __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(initial) : "memory");
  uint32_t low = copy64_bits(a + 1, b + 1);
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) :: "memory");
  memcpy(&out, b + 1, 8);
  if (low != (uint32_t)value || out != value || status != initial) return 2;
  (void)copy64(a + 1, b + 1);
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) :: "memory");
  memcpy(&out, b + 1, 8);
  if (out != value || (status & 0xfff8) != 0x4090 || b[0] || b[9]) return 1;
  return 0;
}
