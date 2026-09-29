// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <stdint.h>

volatile uint8_t high_memory;
volatile uint8_t low_memory;
volatile uint8_t observed_bytes[2];
uint8_t plain_high_memory;
uint8_t plain_low_memory;

__attribute__((noinline))
uint16_t pack_bytes(uint8_t high, uint8_t low) {
  return ((uint16_t)high << 8) | low;
}

__attribute__((noinline))
uint16_t preserve_low_word(uint16_t high, uint16_t low) {
  return ((uint16_t)high << 8) | low;
}

__attribute__((noinline))
uint16_t pack_memory(void) {
  uint8_t high = high_memory;
  uint8_t low = low_memory;
  return ((uint16_t)high << 8) | low;
}

__attribute__((noinline))
uint16_t pack_plain_memory(void) {
  return ((uint16_t)plain_high_memory << 8) | plain_low_memory;
}

__attribute__((noinline))
uint16_t pack_live_registers(uint8_t high, uint8_t low) {
  uint8_t high_byte = high ^ 0xa5u;
  uint8_t low_byte = low + 0x3du;
  observed_bytes[0] = high_byte;
  observed_bytes[1] = low_byte;
  return ((uint16_t)high_byte << 8) | low_byte;
}

__attribute__((noinline))
uint16_t page_color(uint8_t page) {
  return ((uint16_t)page << 8) | 7u;
}

__attribute__((noinline))
uint16_t upper_color(uint8_t low) {
  return 0xa500u | low;
}

__attribute__((noinline))
uint16_t fixed_color(void) { return 0xa57bu; }
