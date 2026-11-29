// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <dos32/bridge.h>
#include <stdint.h>
#include <string.h>

_Static_assert(sizeof(dos32_rm_regs) == 50, "DPMI register image");
int main(void) {
  dos32_rm_regs r = {0};
  dos32_dos_memory block = {0};
  unsigned char data[4] = {1, 2, 3, 4}, readback[4] = {0}, saved[4];
  if (dos32_rm_interrupt(256, &r) != -1 || dos32_rm_interrupt(0x10, 0) != -1)
    return 1;
  r.eax = 0x0f00;
  if (dos32_rm_interrupt(0x10, &r) || (r.eax & 0xff) > 0x13)
    return 2;
  r = (dos32_rm_regs){0};
  r.eax = 0x0100; /* BIOS keyboard status is nonblocking. */
  if (dos32_rm_interrupt(0x16, &r))
    return 12;
  r = (dos32_rm_regs){0};
  r.eax = 0x1130;
  r.ebx = 0x0300;
  if (dos32_rm_interrupt(0x10, &r) || !r.es ||
      dos32_conventional_read(readback,
                              ((uint32_t)r.es << 4) + (r.ebp & 0xffff), 4))
    return 3;
  if (dos32_dos_alloc(16, &block) || !block.segment || !block.selector)
    return 4;
  if (dos32_conventional_write((uint32_t)block.segment << 4, data,
                               sizeof data) ||
      dos32_conventional_read(readback, (uint32_t)block.segment << 4,
                              sizeof readback) ||
      memcmp(data, readback, sizeof data) || dos32_dos_free(&block))
    return 5;
  if (dos32_conventional_read(readback, 0xfffff, 2) != -1 ||
      dos32_dos_alloc(0, &block) != -1 || dos32_dos_free(&block) != -1)
    return 6;
  block.selector = 0xffff;
  if (dos32_dos_free(&block) != -1 || block.selector != 0xffff)
    return 11;
  if (dos32_conventional_read(saved, 0xb8000, sizeof saved) ||
      dos32_conventional_write(0xb8000, data, sizeof data) ||
      dos32_conventional_read(readback, 0xb8000, sizeof readback) ||
      dos32_conventional_write(0xb8000, saved, sizeof saved) ||
      memcmp(data, readback, sizeof data))
    return 7;
  unsigned char index = dos32_in8(0x3c4);
  dos32_out8(0x3c4, index);
  if (dos32_in8(0x3c4) != index)
    return 8;
  r = (dos32_rm_regs){0};
  if (dos32_rm_interrupt(0x33, &r) || (r.eax & 0xffff) != 0xffff)
    return 9;
  r = (dos32_rm_regs){0};
  r.eax = 3;
  if (dos32_rm_interrupt(0x33, &r))
    return 10;
  return 0;
}
