#include "sound279-wire-decode.h"
#include <stdio.h>
#include <string.h>

#define CHECK(x) do { if (!(x)) { \
  fprintf(stderr, "check failed at line %d: %s\n", __LINE__, #x); \
  return 1; } } while (0)

static void put32(unsigned char *p, unsigned int v)
{
  p[0] = (unsigned char)(v >> 24);
  p[1] = (unsigned char)(v >> 16);
  p[2] = (unsigned char)(v >> 8);
  p[3] = (unsigned char)v;
}

static void words(unsigned char *out, const unsigned int *in, unsigned int n)
{
  unsigned int i;
  for (i = 0; i < n; ++i)
    put32(out + 4 * i, in[i]);
}

int main(void)
{
  static const unsigned int sdk_ndma[] = {
    0,56,0,3,13,0,0x02200018,0,0x06200018,12,
    0x02200018,4,0x02200018,4
  };
  static const unsigned int legacy_ndma[] = {
    1,48,0,3,13,0,0x02200018,0,
    0x02200018,4,0x02200018,4
  };
  static const unsigned int sdk_write[] = {
    0,104,0,3,13,0,0x02200018,0x265,0x06200018,12,
    0x02200018,0,0x02200018,0,0x06200018,0,4,0x00090008,
    0x5620,0x3601c,0x02200018,2,0x02200038,0x80000,0x40000,0x2000
  };
  static const unsigned int nsamples[] = { 1,24,0,0,0,1 };
  unsigned char buffer[104], before[104];
  unsigned int i;
  struct snd279_wire_view view;
  struct snd279_component component;

  words(buffer, sdk_ndma, 14);
  memcpy(before, buffer, 56);
  CHECK(snd279_wire_init(&view, buffer, 56) == SND279_WIRE_OK);
  CHECK(view.kind == SND279_WIRE_SDK31 && view.owner == 12 && view.tag == 0);
  CHECK(snd279_wire_next(&view, &component) == SND279_WIRE_OK);
  CHECK(component.type == 4 && component.offset == 40 && component.size == 16);
  CHECK(snd279_wire_next(&view, &component) == SND279_WIRE_DONE);
  CHECK(memcmp(before, buffer, 56) == 0);

  words(buffer, legacy_ndma, 12);
  CHECK(snd279_wire_init(&view, buffer, 48) == SND279_WIRE_OK);
  CHECK(view.kind == SND279_WIRE_LEGACY && view.tag == 0);
  CHECK(snd279_wire_next(&view, &component) == SND279_WIRE_OK);
  CHECK(component.type == 4 && component.offset == 32 && component.size == 16);
  CHECK(snd279_wire_next(&view, &component) == SND279_WIRE_DONE);

  words(buffer, sdk_write, 26);
  CHECK(snd279_wire_init(&view, buffer, 104) == SND279_WIRE_OK);
  CHECK(view.kind == SND279_WIRE_SDK31 && view.tag == 0x265);
  CHECK(snd279_wire_next(&view, &component) == SND279_WIRE_OK);
  CHECK(component.type == 0 && component.offset == 40 && component.size == 40);
  CHECK(snd279_wire_next(&view, &component) == SND279_WIRE_OK);
  CHECK(component.type == 2 && component.offset == 80 && component.size == 24);
  CHECK(snd279_wire_next(&view, &component) == SND279_WIRE_DONE);

  words(buffer, nsamples, 6);
  CHECK(snd279_wire_init(&view, buffer, 24) == SND279_WIRE_OK);
  CHECK(view.kind == SND279_WIRE_NSAMPLES);
  CHECK(snd279_wire_next(&view, &component) == SND279_WIRE_DONE);
/* Simple messages did not receive body right/mapping translation. */
words(buffer, sdk_ndma, 14);
put32(buffer, 1);
CHECK(snd279_wire_init(&view, buffer, 56) == SND279_WIRE_UNSUPPORTED);
words(buffer, sdk_write, 26);
put32(buffer, 1);
CHECK(snd279_wire_init(&view, buffer, 104) == SND279_WIRE_UNSUPPORTED);
words(buffer, sdk_write, 26);
put32(buffer, 1);
put32(buffer + 4, 96);
memmove(buffer + 32, buffer + 40, 64);
CHECK(snd279_wire_init(&view, buffer, 96) == SND279_WIRE_OK);
CHECK(snd279_wire_next(&view, &component) == SND279_WIRE_UNSUPPORTED);
/* Every shorter prefix must fail, clear a stale view, or stop at a
 * complete component boundary; no partial component may be returned. */
for (i = 0; i < 104; ++i) {
  int result;
  words(buffer, sdk_write, 26);
  put32(buffer + 4, i);
  result = snd279_wire_init(&view, buffer, i);
  if (result == SND279_WIRE_OK) {
    do { result = snd279_wire_next(&view, &component); }
    while (result == SND279_WIRE_OK);
    CHECK(result == SND279_WIRE_INVALID || result == SND279_WIRE_DONE);
    CHECK(result != SND279_WIRE_DONE || i == 32 || i == 40 || i == 80);
  } else {
    CHECK(view.bytes == 0);
  }
}
words(buffer, sdk_write, 26);
CHECK(snd279_wire_init(&view, buffer, 103) == SND279_WIRE_INVALID);
CHECK(view.bytes == 0);
words(buffer, sdk_write, 26);
CHECK(snd279_wire_init(&view, buffer, 104) == SND279_WIRE_OK);
put32(buffer + 68, 0);
component.type = 99;
CHECK(snd279_wire_next(&view, &component) == SND279_WIRE_UNSUPPORTED);
CHECK(view.cursor == 40 && component.type == 99);
  puts("sound279 observed wire layouts passed");
  return 0;
}
