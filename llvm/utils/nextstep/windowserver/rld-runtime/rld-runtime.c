/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */

#include <mach-o/rld.h>
#include <stdio.h>
#include <streams/streams.h>

int main(int argc, char **argv) {
  NXStream *stream;
  struct mach_header *loaded_header;
  const char *objects[2];
  unsigned long function_address;
  int (*function)();
  long status;
  int value;

  printf("RLD_FIXTURE_START\n");
  if (argc != 2) {
    printf("RLD_ARGUMENT_ERROR argc=%d\n", argc);
    fflush(stdout);
    return 10;
  }

  stream = NXOpenFile(fileno(stdout), NX_WRITEONLY);
  if (stream == 0) {
    printf("RLD_STREAM_ERROR\n");
    fflush(stdout);
    return 11;
  }

  printf("RLD_BASEFILE_BEGIN\n");
  fflush(stdout);
  status = rld_load_basefile(stream, argv[0]);
  printf("RLD_BASEFILE_STATUS=%ld\n", status);
  fflush(stdout);
  if (status == 0) {
    NXClose(stream);
    return 20;
  }

  objects[0] = argv[1];
  objects[1] = 0;
  loaded_header = 0;
  printf("RLD_MODULE_BEGIN\n");
  fflush(stdout);
  status = rld_load(stream, &loaded_header, objects, 0);
  printf("RLD_MODULE_STATUS=%ld\n", status);
  fflush(stdout);
  if (status == 0) {
    NXClose(stream);
    return 21;
  }

  function_address = 0;
  printf("RLD_LOOKUP_BEGIN\n");
  fflush(stdout);
  status = rld_lookup(stream, "_rld_fixture_value", &function_address);
  printf("RLD_LOOKUP_STATUS=%ld\n", status);
  fflush(stdout);
  if (status == 0 || function_address == 0) {
    NXClose(stream);
    return 22;
  }

  function = (int (*)())function_address;
  value = function();
  printf("RLD_CALL_VALUE=%d\n", value);
  printf("RLD_FIXTURE_PASS=%d\n", value == 42);
  fflush(stdout);
  NXClose(stream);
  return value == 42 ? 0 : 23;
}
