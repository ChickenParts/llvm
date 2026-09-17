/* WatCall returns: differential fixture.
 *
 * LLVM hypothesis (RetCC_IA16): i8/i16 in AX, i32 in DX:AX. i64 split order
 * is recorded as unknown pending disassembly on both sides.
 *
 * Watcom observation: UNCOLLECTED. Collect with:
 *   wcc -ms -s -o watcall-returns.obj watcall-returns.c
 *   wdis -s watcall-returns.obj
 * and record return registers per width in differences.md.
 */

unsigned short __watcall r16(unsigned short a) { return a + 1; }
unsigned long __watcall r32(unsigned short a, unsigned short b) {
  return (unsigned long)a * 1000ul + b;
}
unsigned long long __watcall r64(unsigned short a, unsigned short b) {
  return (unsigned long long)a * 100000ull + b;
}
