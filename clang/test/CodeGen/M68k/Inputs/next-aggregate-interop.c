/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
#include <stdio.h>
struct Large { int x, y, z; };
struct Six { short a, b, c; };
struct One { char c; };
union CharUnion { char c; };
struct CharNested { struct One inner; };
struct Nested { char a; struct One b; char c; };
struct Bits { unsigned short a:12; unsigned short b:8; };
extern struct Large asm_produce(int, int);
extern int asm_call(void);
extern struct One asm_one(void);
extern union CharUnion asm_union(void);
extern struct CharNested asm_nested(void);
extern int asm_call_small(void);
extern struct Six asm_six(int);
struct Large c_produce(int a, int b) {
  struct Large result;
  result.x = a; result.y = b; result.z = 123;
  return result;
}
struct One c_one(void) { struct One v; v.c = 0x5a; return v; }
union CharUnion c_union(void) { union CharUnion v; v.c = 0x5a; return v; }
struct CharNested c_nested(void) { struct CharNested v; v.inner.c = 0x5a; return v; }
int main(void) {
  struct Large v = asm_produce(11, 22);
  struct One one = asm_one();
  union CharUnion u = asm_union();
  struct CharNested n = asm_nested();
  struct Bits b = { 0xabc, 0x5a };
  struct Six six = asm_six(77);
  unsigned char *p = (unsigned char *)&b;
  if (v.x != 11 || v.y != 22 || v.z != 123) return 11;
  if (asm_call() != 0) return 12;
  if (one.c != 0x5a || u.c != 0x5a || n.inner.c != 0x5a ||
      asm_call_small() != 0) return 17;
  if (six.a != 1 || six.b != 2 || six.c != 3) return 15;
  if (sizeof(struct One) != 2 || sizeof(struct Nested) != 6 ||
      __builtin_offsetof(struct Nested, b) != 2) return 13;
  if (p[0] != 0xab || p[1] != 0xc5 || p[2] != 0xa0) return 14;
  b.a = 0x123; b.b = 0xe7;
  if (p[0] != 0x12 || p[1] != 0x3e || p[2] != 0x70 ||
      b.a != 0x123 || b.b != 0xe7) return 16;
  puts("NEXT_AGGREGATE_ABI_PASS");
  return 0;
}
