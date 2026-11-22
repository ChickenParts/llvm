/* Additional original LLVM test fixtures for the IA16 size/ABI acceptance. */
typedef unsigned char byte;
typedef unsigned short word;
typedef byte __attribute__((address_space(2))) *stack_bytes;

int dense_values(int);
void dense_calls(int);
int jump_dispatch(int);
static volatile int recorded_action;
void action(int value) { recorded_action = value; }
void jump_action0(void) { recorded_action = 5; }
void jump_action1(void) { recorded_action = 9; }
void jump_action2(void) { recorded_action = 1; }
void jump_action3(void) { recorded_action = 7; }
void jump_action4(void) { recorded_action = 2; }
void jump_action5(void) { recorded_action = 3; }
void jump_action6(void) { recorded_action = 4; }
void jump_action7(void) { recorded_action = 8; }

__attribute__((noinline)) static _Bool zero(word x) { return x == 0; }
__attribute__((noinline)) static word conjunction(byte a, byte b) {
  return a <= 2 && a == b ? 1 : 0xffff;
}
__attribute__((noinline)) static _Bool byte_less(byte a, byte b) {
  return a < b;
}

__attribute__((noinline)) static int fill_words(void) {
  _Alignas(2) byte words[18] = {0};
  _Alignas(2) byte odd[17];
  byte unaligned[19];
  __builtin_memset(odd, 0x5a, sizeof(odd));
  __builtin_memset(unaligned + 1, 0x39, 18);
  /* Escape SS offsets rather than default-model memory operands: compact and
     large use far default pointers, but these three objects are on SS. */
  __asm__ volatile("" : : "r"((word)(stack_bytes)words),
                           "r"((word)(stack_bytes)odd),
                           "r"((word)(stack_bytes)unaligned) : "memory");
  for (word i = 0; i < 18; ++i)
    if (words[i] != 0 || unaligned[i + 1] != 0x39)
      return 0;
  for (word i = 0; i < sizeof(odd); ++i)
    if (odd[i] != 0x5a)
      return 0;
  return 1;
}

int ia16_fastcc_extra_test(void) {
  static const int values[] = {11, 22, 37, 41, 59, 63, 77, 81};
  static const int arguments[] = {5, 9, 1, 7, 2, 3, 4, 8};
  static const word edges[] = {0, 1, 2, 127, 128, 255, 256,
                               32767, 32768u, 65535u};
  static const struct {
    byte a, b, less;
    word both;
  } pairs[] = {{0, 0, 0, 1}, {0, 1, 1, 0xffff}, {1, 1, 0, 1},
               {2, 2, 0, 1}, {3, 3, 0, 0xffff}, {127, 128, 1, 0xffff},
               {128, 127, 0, 0xffff}, {0, 255, 1, 0xffff},
               {255, 0, 0, 0xffff}, {255, 255, 0, 0xffff}};
  for (word i = 0; i < 8; ++i) {
    recorded_action = -1;
    if (dense_values(i) != values[i])
      return 0;
    dense_calls(i);
    if (recorded_action != arguments[i])
      return 0;
    recorded_action = -1;
    if (jump_dispatch(i) != values[i] || recorded_action != arguments[i])
      return 0;
  }
  if (dense_values(-1) != 0 || dense_values(8) != 0 ||
      dense_values(-32768) != 0 || dense_values(32767) != 0)
    return 0;
  recorded_action = -1;
  if (jump_dispatch(-1) != 0 || jump_dispatch(8) != 0 ||
      jump_dispatch(-32768) != 0 || jump_dispatch(32767) != 0 ||
      recorded_action != -1)
    return 0;
  for (word i = 0; i < sizeof(edges) / sizeof(edges[0]); ++i)
    if (zero(edges[i]) != (i == 0))
      return 0;
  for (word i = 0; i < sizeof(pairs) / sizeof(pairs[0]); ++i)
    if (conjunction(pairs[i].a, pairs[i].b) != pairs[i].both ||
        byte_less(pairs[i].a, pairs[i].b) != pairs[i].less)
      return 0;
  return fill_words();
}
