// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <stdint.h>

extern volatile uint8_t high_memory;
extern volatile uint8_t low_memory;
extern volatile uint8_t observed_bytes[2];
extern uint8_t plain_high_memory;
extern uint8_t plain_low_memory;

extern uint16_t pack_bytes(uint8_t high, uint8_t low);
extern uint16_t pack_bytes_dirty(uint16_t high_word, uint16_t low_word);
extern uint16_t preserve_low_word(uint16_t high, uint16_t low);
extern uint16_t pack_memory(void);
extern uint16_t pack_plain_memory(void);
extern uint16_t pack_live_registers(uint8_t high, uint8_t low);
extern uint16_t page_color(uint8_t page);
extern uint16_t upper_color(uint8_t low);
extern uint16_t fixed_color(void);

int test_main(void) {
  if (fixed_color() != 0xa57bu)
    return 1;
  if (preserve_low_word(0, 0x1234u) != 0x1234u)
    return 7;

  for (uint16_t high = 0; high != 256; ++high) {
    uint16_t page = (uint16_t)(high << 8) | 7u;
    if (page_color((uint8_t)high) != page)
      return 2;

    for (uint16_t low = 0; low != 256; ++low) {
      uint16_t expected = (uint16_t)(high << 8) | low;
      uint16_t dirty_high = (uint16_t)(0xa500u | high);
      uint16_t dirty_low = (uint16_t)(0x5a00u | low);

      if (pack_bytes_dirty(dirty_high, dirty_low) != expected)
        return 3;
      if (preserve_low_word(dirty_high, dirty_low) !=
          (uint16_t)(expected | 0x5a00u))
        return 7;

      plain_high_memory = (uint8_t)high;
      plain_low_memory = (uint8_t)low;
      if (pack_plain_memory() != expected)
        return 8;

      high_memory = (uint8_t)high;
      low_memory = (uint8_t)low;
      if (pack_memory() != expected)
        return 4;

      uint8_t live_high = (uint8_t)high ^ 0xa5u;
      uint8_t live_low = (uint8_t)(low + 0x3du);
      uint16_t live_expected = ((uint16_t)live_high << 8) | live_low;
      if (pack_live_registers((uint8_t)high, (uint8_t)low) != live_expected ||
          observed_bytes[0] != live_high || observed_bytes[1] != live_low)
        return 5;

      if (upper_color((uint8_t)low) != (uint16_t)(0xa500u | low))
        return 6;
    }
  }
  return 0;
}
