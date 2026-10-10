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

static void finish(unsigned char value) {
  __asm__ volatile("outb %0, $0xf4" : : "a"(value));
  for (;;)
    __asm__ volatile("hlt");
}

void test_entry(void) {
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

  finish(observed_segment == 0x4000 && stack_bytes_ok && near_bytes_ok &&
                 sentinels_ok
             ? 0x10
             : 0x11);
}
