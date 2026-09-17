/* Scalar WatCall arguments: 1..5 i16 args.
 *
 * LLVM hypothesis (CC_IA16_WatCall): AX, DX, BX, CX then stack, callee
 * cleans spilled bytes (sum5 ends in `retw $2`).
 *
 * Watcom observation: UNCOLLECTED. Collect with:
 *   wcc -ms -s -o watcall-scalar.obj watcall-scalar-args.c
 *   wdis -s watcall-scalar.obj
 * and record per-function entry registers, stack slots, and cleanup in
 * asm-observations/watcall-scalar.wdis.txt + differences.md.
 */

int __watcall w1(unsigned short a) { return a; }
int __watcall w2(unsigned short a, unsigned short b) { return a + b; }
int __watcall w3(unsigned short a, unsigned short b, unsigned short c) {
  return a + b + c;
}
int __watcall w4(unsigned short a, unsigned short b, unsigned short c,
                 unsigned short d) {
  return a + b + c + d;
}
int __watcall w5(unsigned short a, unsigned short b, unsigned short c,
                 unsigned short d, unsigned short e) {
  return a + b + c + d + e;
}
