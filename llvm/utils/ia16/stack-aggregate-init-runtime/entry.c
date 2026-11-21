typedef unsigned char __attribute__((address_space(2))) *stack_byte_ptr_t;
typedef unsigned char __far *far_byte_ptr_t;

volatile unsigned short observed_segment;
volatile unsigned char stack_bytes_ok;
volatile unsigned char near_bytes_ok;
volatile unsigned char sentinels_ok;

__attribute__((noinline)) void consume(far_byte_ptr_t buffer) {
  observed_segment = __builtin_ia16_segment(
      (unsigned long)(void __far *)buffer);
  stack_bytes_ok = 1;
  for (unsigned short i = 0; i < 136; ++i)
    if (buffer[i] != 0)
      stack_bytes_ok = 0;
}

void aggregate_on_stack(void) {
  unsigned char buffer[136] = {0};
  consume((far_byte_ptr_t)(stack_byte_ptr_t)&buffer[0]);
}

// Keep a real near/DS memset in the fixture. The backend must preserve this
// ABI while recovering SS only for the aggregate alloca above.
__attribute__((noinline)) void *memset(void *destination, int value,
                                       unsigned short size) {
  unsigned char *bytes = destination;
  for (unsigned short i = 0; i < size; ++i)
    bytes[i] = (unsigned char)value;
  return destination;
}

__attribute__((noinline)) void ordinary_near_memset(unsigned char *buffer) {
  (void)memset(buffer, 0x39, 136);
}

unsigned char near_buffer[136];

__attribute__((noinline)) unsigned short small_stack_fill(void) {
  _Alignas(2) unsigned char buffer[18] = {0};
  __asm__ volatile("" : : "m"(buffer) : "memory");
  for (unsigned short i = 0; i < sizeof(buffer); ++i)
    if (buffer[i] != 0)
      return 0;
  return 1;
}

static void finish(unsigned char value) {
  __asm__ volatile("outb %0, $0xf4" : : "a"(value));
  for (;;)
    __asm__ volatile("hlt");
}

void test_entry(void) {
  unsigned short original_es, final_es, final_flags;
  __asm__ volatile("movw %%es, %0" : "=r"(original_es));
  // The IA16 ABI permits DF on entry. Native string initialization must
  // establish forward direction without changing the caller's ES.
  __asm__ volatile("std" : : : "dirflag");
  unsigned short small_fill_ok = small_stack_fill();
  __asm__ volatile("movw %%es, %0; pushfw; popw %1"
                   : "=r"(final_es), "=r"(final_flags));
  aggregate_on_stack();
  ordinary_near_memset(near_buffer);
  near_bytes_ok = 1;
  for (unsigned short i = 0; i < 136; ++i)
    if (near_buffer[i] != 0x39)
      near_bytes_ok = 0;

  sentinels_ok = 1;
  volatile unsigned char __far *sentinel =
      (unsigned char __far *)(unsigned long)
          __builtin_ia16_mkfp(0x1000, 0xe000);
  for (unsigned short i = 0; i < 4096; ++i)
    if (sentinel[i] != 0xa5)
      sentinels_ok = 0;

  finish(small_fill_ok && original_es == final_es && !(final_flags & 0x0400) &&
                 observed_segment == 0x4000 && stack_bytes_ok && near_bytes_ok &&
                 sentinels_ok
             ? 0x10
             : 0x11);
}
