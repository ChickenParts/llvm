/* Preprocessor / keyword fixture: differential, not a green claim.
 *
 * LLVM hypothesis:
 *   - __WATCOMC__ is NOT defined unless an explicit tested profile warrants it.
 *   - far/near/__far/__near/_far/_near map to address spaces (AS3/AS2).
 *   - __watcall/_watcall select x86_watcallcc.
 *
 * Watcom observation: UNCOLLECTED. Collect with:
 *   wcc -ms -w4 -e -dTEST_WATCOM_PP preprocessor-keywords-fixture.c
 * and record predefined macros (__WATCOMC__, __WATCOM_CPLUSPLUS__, model
 * macros) plus keyword acceptance in differences.md.
 */
#ifndef __WATCOMC__
/* Expected under Clang without the compat profile: no Watcom identity. */
#endif

int __watcall kw_add(unsigned short a, unsigned short b);
int _watcall alias_add(unsigned short a);

int far *far_ptr;
int near *near_ptr;
void __far *generic_far;
