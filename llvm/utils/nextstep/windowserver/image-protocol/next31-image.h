/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
#ifndef NEXT31_IMAGE_H
#define NEXT31_IMAGE_H

/* Big-endian Mach/m68k wire words. No host bit-field or pointer ABI dependency. */
static unsigned long Next31ImageWord(const unsigned char *p)
{
  return (unsigned long)p[0] << 24 | (unsigned long)p[1] << 16 |
         (unsigned long)p[2] << 8 | p[3];
}
static void Next31ImagePut(unsigned char *p, unsigned long n)
{
  p[0] = n >> 24; p[1] = n >> 16; p[2] = n >> 8; p[3] = n;
}

/* Lossless adapter for the packed subset representable by PS45.8 ImageMessage.
 * Validate everything before modifying the received buffer. Legacy3053 remains
 * unchanged and is still checked by its original receiver. No OOL memory is
 * copied, accessed or freed here; ownership stays with the archived receiver.
 * Return zero for malformed OR unsupported newer layouts, without mutation.
 */
static int Next31NormalizeImage(unsigned char *m, unsigned long available)
{
  unsigned long n, width, height, spp, bps, planar, alpha, color, row, bpp;
  unsigned long pixel, required, channels, cursor, i, len, inline_data;
  unsigned long first_len = 0, first_inline = 0;
  if (available < 24) return 0;
  if (Next31ImageWord(m + 20) == 3053) return 1;
  n = Next31ImageWord(m + 4);
  if (Next31ImageWord(m + 20) != 3057 || n < 116 || n > available ||
      Next31ImageWord(m + 24) != 0x02200028UL ||
      Next31ImageWord(m + 32) != 1 || /* observed tagged-message envelope */
      Next31ImageWord(m + 36) != 0x022000a8UL ||
      Next31ImageWord(m + 40) != 2 ||
      Next31ImageWord(m + 80) != 0x0a200048UL) return 0;
  width = Next31ImageWord(m + 44); height = Next31ImageWord(m + 48);
  spp = Next31ImageWord(m + 52); bps = Next31ImageWord(m + 56);
  planar = Next31ImageWord(m + 60); alpha = Next31ImageWord(m + 64);
  color = Next31ImageWord(m + 68); row = Next31ImageWord(m + 72);
  bpp = Next31ImageWord(m + 76);
  if (!width || width > 0x7fffffffUL || !height || height > 0x7fffffffUL ||
      !spp || spp > 5 || planar > 1 || alpha > 1 ||
      (bps != 1 && bps != 2 && bps != 4 && bps != 8)) return 0;
  /* The legacy renderer infers color space from component count and assumes
   * OneIsWhite gray. Do not silently accept the opposite gray polarity. */
  if (!((color == 1 && spp == 1 + alpha) ||
        (color == 2 && spp == 3 + alpha) ||
        (color == 5 && spp == 4 + alpha))) return 0;
  pixel = bps * (planar ? 1 : spp);
  if (bpp != pixel || width > (0x7fffffffUL - 7) / pixel) return 0;
  if (row != (width * pixel + 7) / 8 || row > 0x7fffffffUL / height) return 0;
  required = row * height;
  /* Preserve signed/flipped rectangles, but never divide by zero/nonfinite. */
  for (i = 84; i < 100; i += 4)
    if ((Next31ImageWord(m + i) & 0x7f800000UL) == 0x7f800000UL) return 0;
  if (!(Next31ImageWord(m + 92) & 0x7fffffffUL) ||
      !(Next31ImageWord(m + 96) & 0x7fffffffUL)) return 0;
  channels = planar ? spp : 1;
  cursor = 100;
  for (i = 0; i < channels; ++i) {
    unsigned long descriptor, span;
    if (cursor > n || n - cursor < 12) return 0;
    descriptor = Next31ImageWord(m + cursor);
    if ((descriptor & ~0x0aUL) != 4 ||
        Next31ImageWord(m + cursor + 4) != 0x00090008UL) return 0;
    inline_data = (descriptor & 8) != 0;
    len = Next31ImageWord(m + cursor + 8);
    if (len < required || len > 0x7fffffffUL) return 0;
    /* Archived cleanup uses the first channel's allocation kind and length. */
    if (i && (len != first_len || inline_data != first_inline)) return 0;
    first_len = len; first_inline = inline_data;
    cursor += 12;
    span = inline_data ? (len + 3) & ~3UL : 4;
    if (span > n - cursor) return 0;
    if (!inline_data) {
      unsigned long address = Next31ImageWord(m + cursor);
      if (!address || address > 0xffffffffUL - len) return 0;
    }
    cursor += span;
  }
  if (cursor != n) return 0;
  /* From this point conversion cannot fail. Forward copy is overlap-safe
   * because both source ranges move toward lower addresses. */
  for (i = 0; i < 28; ++i) m[36 + i] = m[44 + i];
  for (i = 80; i < n; ++i) m[i - 16] = m[i];
  Next31ImagePut(m + 20, 3053);
  Next31ImagePut(m + 24, 0x02200098UL);
  Next31ImagePut(m + 4, n - 16);
  return 1;
}
#endif
