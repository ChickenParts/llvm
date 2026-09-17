/* Near/far pointer fixture: differential.
 *
 * LLVM hypothesis: near = 16-bit offset (AS2), far = 32-bit seg:off (AS3),
 * MK_FP/FP_SEG/FP_OFF lower via __builtin_ia16_mkfp/segment/offset.
 *
 * Watcom observation: UNCOLLECTED. Collect with:
 *   wcc -ms -s -o near-far.obj near-far-pointers.c
 *   wdis -s near-far.obj
 * and record segment:offset construction, normalization, and comparison
 * semantics in differences.md. In particular, huge-pointer normalization
 * (offset kept in 0..0xF) is NOT implemented by LLVM (see IA16TargetInfo
 * MVP note) and must be recorded as a known difference if observed.
 */

int near *make_near(int near *p) { return p; }
void __far *make_far(void) { return __builtin_ia16_mkfp(0x1234, 0x5678); }
unsigned short take_seg(void __far *p) { return __builtin_ia16_segment(p); }
unsigned short take_off(void __far *p) { return __builtin_ia16_offset(p); }
