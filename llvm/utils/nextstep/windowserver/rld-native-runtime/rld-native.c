/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
#include <mach-o/rld.h>
#include <stdio.h>
#include <streams/streams.h>
int rld_fixture_helper(void) { return 1; }
static int fail(NXStream *s, const char *phase, int code) {
  char *p;
  int n, cap;
  printf("RLD_NATIVE_FAIL phase=%s code=%d\n", phase, code);
  if (s) {
    NXFlush(s);
    NXGetMemoryBuffer(s, &p, &n, &cap);
    if (n > 0) fwrite(p, 1, n, stdout);
    NXCloseMemory(s, NX_FREEBUFFER);
  }
  fflush(stdout);
  return code;
}
int main(int argc, char **argv) {
  NXStream *s;
  struct mach_header *header;
  const char *objects[2];
  char *errors;
  unsigned long address;
  int length, before_length, capacity, cycle, value;
  long status;
  printf("RLD_NATIVE_START\n");
  fflush(stdout);
  if (argc != 2) return fail(0, "arguments", 10);
  s = NXOpenMemory(0, 0, NX_READWRITE);
  if (!s) return fail(0, "stream", 11);
  for (cycle = 0; cycle != 2; ++cycle) {
    status = rld_load_basefile(s, argv[0]);
    printf("RLD_NATIVE_BASE cycle=%d status=%ld\n", cycle, status);
    fflush(stdout);
    if (status != 1) return fail(s, "basefile", 20);
    address = 123;
    status = rld_lookup(s, "_rld_native_deliberately_missing", &address);
    if (status != 0 || address != 0) return fail(s, "missing-lookup", 21);
    header = 0;
    objects[0] = "/private/tmp/rld-native-no-such-module.o";
    objects[1] = 0;
    NXFlush(s);
    NXGetMemoryBuffer(s, &errors, &before_length, &capacity);
    status = rld_load(s, &header, objects, 0);
    NXFlush(s);
    NXGetMemoryBuffer(s, &errors, &length, &capacity);
    printf("RLD_NATIVE_FAILED_LOAD cycle=%d status=%ld errors=%d\n", cycle, status, length);
    fflush(stdout);
    if (status != 0 || header != 0 || length <= before_length) return fail(s, "missing-file", 22);
    objects[0] = argv[1];
    status = rld_load(s, &header, objects, 0);
    printf("RLD_NATIVE_LOAD cycle=%d status=%ld\n", cycle, status);
    fflush(stdout);
    if (status != 1 || !header) return fail(s, "module-load", 23);
    address = 0;
    status = rld_lookup(s, "_rld_fixture_value", &address);
    if (status != 1 || !address) return fail(s, "lookup", 24);
    value = ((int (*)(void))address)();
    printf("RLD_NATIVE_CALL cycle=%d value=%d\n", cycle, value);
    fflush(stdout);
    if (value != 42) return fail(s, "call", 25);
    status = rld_unload_all(s, 1);
    printf("RLD_NATIVE_UNLOAD cycle=%d deallocate=1 status=%ld\n", cycle, status);
    fflush(stdout);
    if (status != 1) return fail(s, "unload", 26);
    address = 123;
    status = rld_lookup(s, "_rld_fixture_value", &address);
    if (status != 0 || address != 0) return fail(s, "stale-lookup", 27);
    if (rld_unload_all(s, 1) != 0) return fail(s, "empty-unload", 28);
  }
  NXCloseMemory(s, NX_FREEBUFFER);
  printf("RLD_NATIVE_PASS cycles=2\n");
  fflush(stdout);
  return 0;
}
