/* Multiword WatCall arguments: measured small-model i32 subset.
 *
 * Open Watcom WCC 2.0 beta (Jan 7 2025), compiled with -0 -ms -s -od,
 * assigns an unsigned long's low/high words to AX:DX, then BX:CX for a
 * second long. Scalar words use the first free register in AX, DX, BX, CX.
 * A long uses a pair only when one full pair is free; otherwise the long and
 * every later argument use the stack. See the captured wdis output in
 * asm-observations/watcall-multiword.wdis.txt. The i64 fixture remains outside
 * this measured compatibility slice.
 */

unsigned long __watcall m32_1(unsigned long a) { return a; }
unsigned long __watcall m32_2(unsigned long a, unsigned long b) {
  return a + b;
}
unsigned long long __watcall m64_1(unsigned long long a) { return a; }

/* The first scalar occupies AX, so AX:DX is incomplete. The long uses the
 * free BX:CX pair and the last scalar fills the remaining DX register. */
unsigned long __watcall m_mix(unsigned short a, unsigned long b,
                              unsigned short c) {
  return a + b + c;
}

/* Three scalar arguments leave no complete pair, so this long and the final
 * scalar use three consecutive stack words. */
unsigned long __watcall m_spill(unsigned short a, unsigned short b,
                                unsigned short c, unsigned long d,
                                unsigned short e) {
  return a + b + c + d + e;
}
