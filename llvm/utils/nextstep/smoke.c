/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */

/* Integer-only smoke test; this does not assert NeXT SDK ABI compatibility. */
extern int next_write(int fd, const char *buffer, unsigned count);

volatile int next_smoke_value = 19;

int main(void) {
  static const char marker[] = "LLVM-NEXTSTEP-STATIC-PASS\n";
  if (next_smoke_value + 23 != 42)
    return 11;
  if (next_write(1, marker, sizeof(marker) - 1) != sizeof(marker) - 1)
    return 12;
  return 0;
}
