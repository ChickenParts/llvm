/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
#include <stdio.h>
struct Node { unsigned char tag; int value; };
union Piece { struct Node *node; unsigned bits; };
struct Half { unsigned short word; };
struct Pair { unsigned high, low; };
struct FloatBits { float value; };
extern union Piece piece_bridge(union Piece, int);
extern struct Half half_bridge(int);
extern struct Pair pair_bridge(int);
extern struct FloatBits float_bridge(int);
static struct Node *expected;
static int bad_arguments;
void *check_piece(struct Node *node, int cause) {
  if (node != expected || cause != 2) {
    bad_arguments = 1;
    printf("ABI_BAD_ARGUMENTS pointer=%p cause=%x\n", node, cause);
    return 0;
  }
  return node;
}
int main(void) {
  struct Node node = {98, 42};
  union Piece input, result;
  struct Half half;
  struct Pair pair;
  struct FloatBits floating;
  expected = &node;
  input.node = &node;
  result = piece_bridge(input, 2);
  if (bad_arguments || result.node != &node) {
    puts("ABI_UNION_FAIL");
    return 11;
  }
  half = half_bridge(0);
  if (half.word != 0x1234) return 12;
  pair = pair_bridge(0);
  if (pair.high != 0x12345678 || pair.low != 0x9abcdef0) return 13;
  floating = float_bridge(0);
  if (floating.value != 1.5f) return 14;
  puts("ABI_REGISTER_AGGREGATE_PASS union32 half16 pair64 float32");
  return 0;
}
