/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
/*
 * Read a gmon.out left by the original PROF fixture and report a compact
 * serial-console receipt. This executable uses normal CRT0 so it does not
 * replace the profiler output when it exits.
 */
#include <errno.h>
#include <fcntl.h>
#include <sys/types.h>
#include <unistd.h>

#define HEADER_SIZE 12
#define ARC_SIZE 12
#define HISTOGRAM_CHUNK 256

static unsigned long read_be32(const unsigned char *bytes)
{
  return ((unsigned long)bytes[0] << 24) |
         ((unsigned long)bytes[1] << 16) |
         ((unsigned long)bytes[2] << 8) |
         (unsigned long)bytes[3];
}

/* Returns 1 for a full record, 0 for clean EOF, and -1 for a short/error read. */
static int read_record(int descriptor, unsigned char *bytes, size_t length)
{
  size_t offset = 0;

  while (offset < length) {
    int amount = read(descriptor, bytes + offset, length - offset);
    if (amount < 0) {
      if (errno == EINTR)
        continue;
      return -1;
    }
    if (amount == 0)
      return offset == 0 ? 0 : -1;
    offset += (size_t)amount;
  }
  return 1;
}

static int skip_bytes(int descriptor, unsigned long length)
{
  unsigned char buffer[HISTOGRAM_CHUNK];

  while (length != 0) {
    size_t amount = length > HISTOGRAM_CHUNK
      ? HISTOGRAM_CHUNK : (size_t)length;
    if (read_record(descriptor, buffer, amount) != 1)
      return 0;
    length -= (unsigned long)amount;
  }
  return 1;
}

static int write_all(int descriptor, const char *bytes, size_t length)
{
  size_t offset = 0;

  while (offset < length) {
    int amount = write(descriptor, bytes + offset, length - offset);
    if (amount < 0) {
      if (errno == EINTR)
        continue;
      return 0;
    }
    if (amount == 0)
      return 0;
    offset += (size_t)amount;
  }
  return 1;
}

static size_t append_literal(char *output, size_t offset, const char *text)
{
  while (*text != '\0')
    output[offset++] = *text++;
  return offset;
}

static size_t append_hex32(char *output, size_t offset, unsigned long value)
{
  static const char digits[] = "0123456789abcdef";
  int shift;

  for (shift = 28; shift >= 0; shift -= 4)
    output[offset++] = digits[(value >> shift) & 15];
  return offset;
}

static size_t append_decimal(char *output, size_t offset,
                             unsigned long value)
{
  char reverse[16];
  size_t count = 0;

  do {
    reverse[count++] = (char)('0' + value % 10);
    value /= 10;
  } while (value != 0 && count < sizeof(reverse));
  while (count != 0)
    output[offset++] = reverse[--count];
  return offset;
}

static int fail(const char *message)
{
  size_t length = 0;
  while (message[length] != '\0')
    ++length;
  write_all(2, message, length);
  return 1;
}

static int verify_gmon_output(const char *path)
{
  unsigned char header[HEADER_SIZE];
  unsigned char arc[ARC_SIZE];
  unsigned long low_pc;
  unsigned long high_pc;
  unsigned long histogram_size;
  unsigned long arc_count = 0;
  unsigned long first_arc_count = 0;
  int descriptor;
  int state;

  descriptor = open(path, O_RDONLY, 0);
  if (descriptor < 0)
    return fail("PROF-GMON-OUT-FAIL cannot open gmon.out\n");
  if (read_record(descriptor, header, sizeof(header)) != 1) {
    close(descriptor);
    return fail("PROF-GMON-OUT-FAIL truncated gmon.out header\n");
  }

  low_pc = read_be32(header);
  high_pc = read_be32(header + 4);
  histogram_size = read_be32(header + 8);
  if (low_pc >= high_pc || histogram_size < HEADER_SIZE ||
      ((histogram_size - HEADER_SIZE) & 1) != 0) {
    close(descriptor);
    return fail("PROF-GMON-OUT-FAIL invalid gmon.out header\n");
  }
  if (!skip_bytes(descriptor, histogram_size - HEADER_SIZE)) {
    close(descriptor);
    return fail("PROF-GMON-OUT-FAIL truncated histogram\n");
  }

  for (;;) {
    unsigned long from_pc;
    unsigned long self_pc;
    unsigned long count;

    state = read_record(descriptor, arc, sizeof(arc));
    if (state == 0)
      break;
    if (state < 0) {
      close(descriptor);
      return fail("PROF-GMON-OUT-FAIL truncated rawarc\n");
    }
    from_pc = read_be32(arc);
    self_pc = read_be32(arc + 4);
    count = read_be32(arc + 8);
    if (from_pc < low_pc || from_pc >= high_pc ||
        self_pc < low_pc || self_pc >= high_pc || count == 0) {
      close(descriptor);
      return fail("PROF-GMON-OUT-FAIL invalid rawarc\n");
    }
    if (arc_count == 0)
      first_arc_count = count;
    ++arc_count;
  }
  if (close(descriptor) != 0)
    return fail("PROF-GMON-OUT-FAIL close failed\n");
  if (arc_count == 0)
    return fail("PROF-GMON-OUT-FAIL no complete nonzero call arc\n");

  {
    char output[128];
    size_t length = 0;
    length = append_literal(output, length,
                            "PROF-GMON-OUT-PASS low=0x");
    length = append_hex32(output, length, low_pc);
    length = append_literal(output, length, " high=0x");
    length = append_hex32(output, length, high_pc);
    length = append_literal(output, length, " arcs=");
    length = append_decimal(output, length, arc_count);
    length = append_literal(output, length, " count=");
    length = append_decimal(output, length, first_arc_count);
    output[length++] = '\n';
    if (!write_all(1, output, length))
      return fail("PROF-GMON-OUT-FAIL serial write failed\n");
  }
  return 0;
}

int main(int argc, char **argv)
{
  if (argc > 2)
    return fail("usage: libc-prof-gmon-output-probe [gmon.out]\n");
  return verify_gmon_output(argc == 2 ? argv[1] : "gmon.out");
}
