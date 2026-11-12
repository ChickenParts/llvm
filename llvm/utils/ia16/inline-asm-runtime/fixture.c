/* The object has its own selector; DS and SS point at different segments. */
#ifdef EXPLICIT_FAR_GLOBAL
static unsigned short state[4]
    __attribute__((address_space(3), section(".farobject")));
#else
static unsigned short state[4] __attribute__((section(".farobject")));
#endif
extern const unsigned short __attribute__((address_space(7))) cs_word;

typedef unsigned short __attribute__((address_space(2))) stack_word;
typedef unsigned short __attribute__((address_space(4))) huge_word;

__attribute__((noinline)) void huge_stack_write(stack_word *p) {
  huge_word *q = (huge_word *)p;
  __asm__ volatile("movw $0x7bcd, %0" : "=m"(*q));
}

int verify(void) {
  unsigned short value;
  __asm__ volatile("movw $0x1357, %0" : "=m"(state[0]));
  __asm__ volatile("movw %1, %0" : "=r"(value) : "m"(state[0]));
  if (value != 0x1357)
    return 1;
  __asm__ volatile("incw %0" : "+m"(state[0]));
  __asm__ volatile("movw %1, %%ax; addw %%ax, %0"
                   : "+m"(state[0]) : "m"(state[3]) : "ax", "cc");
  __asm__ volatile("movw %1, %0" : "=r"(value) : "m"(state[0]));
  if (value != 0x135b)
    return 2;
  __asm__ volatile("movw %1, %0" : "=r"(value) : "m"(cs_word));
  if (value != 0x9090)
    return 3;
  __asm__ volatile("movw $0x2468, %0" : "=m"(value));
  return value != 0x2468;
}
