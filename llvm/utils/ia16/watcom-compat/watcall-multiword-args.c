/* Multiword WatCall arguments: hypothesis to compare, NOT an oracle.
 *
 * LLVM hypothesis (CC_IA16_WatCall in X86CallingConv.td): only i16 goes in
 * AX/DX/BX/CX; i32/i64 go on the stack. Watcom register calling conventions
 * commonly pack 32-bit values into register pairs (e.g. EAX/EDX on 32-bit,
 * AX:DX or DX:AX pairs on 16-bit). The true 16-bit Watcom layout must be
 * measured from wdis output before any claim is made.
 *
 * Watcom observation: UNCOLLECTED. Collect with:
 *   wcc -ms -s -o watcall-multiword.obj watcall-multiword-args.c
 *   wdis -s watcall-multiword.obj
 * and record, per function, which registers carry each word in
 * asm-observations/watcall-multiword.wdis.txt + differences.md.
 */

unsigned long __watcall m32_1(unsigned long a) { return a; }
unsigned long __watcall m32_2(unsigned long a, unsigned long b) {
  return a + b;
}
unsigned long long __watcall m64_1(unsigned long long a) { return a; }
/* Mixed widths stress register packing vs stack spill hypotheses. */
unsigned long __watcall m_mix(unsigned short a, unsigned long b,
                              unsigned short c) {
  return a + b + c;
}
