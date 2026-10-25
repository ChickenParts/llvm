/* Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
 * SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
 */

typedef unsigned char u8;
typedef unsigned short u16;
typedef struct { u16 ax, bx, cx, dx, si, di, bp, ds, es, flags; } regs_t;

volatile u16 observations[8];
volatile u16 observation_count;

void observe(u16 value) {
  if (observation_count < 8)
    observations[observation_count++] = value;
}

void mutate(regs_t *registers) {
  (void)registers;
}

static void put_debug(u8 value) {
  __asm__ volatile("outb %0, $0xe9" : : "a"(value));
}

static u8 hex_digit(u8 value) {
  return value < 10 ? (u8)('0' + value) : (u8)('A' + value - 10);
}

static void put_hex(u16 value) {
  put_debug(hex_digit((u8)(value >> 12)));
  put_debug(hex_digit((u8)((value >> 8) & 15)));
  put_debug(hex_digit((u8)((value >> 4) & 15)));
  put_debug(hex_digit((u8)(value & 15)));
}

u16 report_and_check(void) {
  static const u16 expected[4] = {0x444f, 0x444f, 0x444e, 0x444f};
  u16 failure = observation_count != 8;
  for (u16 i = 0; i < 4; ++i) {
    if (i)
      put_debug(',');
    put_hex(observations[i * 2]);
    if (observations[i * 2] != expected[i])
      failure = 1;
    if (observations[i * 2 + 1] != 1)
      failure = 1;
  }
  put_debug('\r');
  put_debug('\n');
  return failure;
}
