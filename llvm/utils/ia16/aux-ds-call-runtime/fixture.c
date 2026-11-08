// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
typedef unsigned char __far *farptr;
#define NEAR __attribute__((address_space(5)))
#define NOINLINE __attribute__((noinline))
#ifdef AUX_DEFINITIONS_ONLY
extern volatile unsigned resident __asm__("resident");
#else
volatile unsigned resident __asm__("resident");
#endif
extern unsigned char resident_segment[] __asm__("__resident_segment");

#pragma aux callee_ds "callee_ds" parm [ds si] [ax] value [ax]
[[clang::ia16_loadds(resident_segment)]]
unsigned callee_ds(farptr p, unsigned extra) NEAR NOINLINE;
#pragma aux result_ds_preserved "result_ds_preserved" parm [ds si] value [ds bx] modify exact [bx]
[[clang::ia16_loadds(resident_segment)]]
farptr result_ds_preserved(farptr p) NEAR NOINLINE;
#pragma aux c_packed "c_packed" parm [ax] [dx] value [ax cf]
unsigned long c_packed(unsigned value, unsigned flag) NEAR NOINLINE;

#ifndef AUX_DEFINITIONS_ONLY
#pragma aux asm_roundtrip "asm_roundtrip" parm [ds si] value [ds bx]
farptr asm_roundtrip(farptr) NEAR;
#pragma aux asm_io "asm_io" parm routine [] modify nomemory
unsigned asm_io(void) NEAR;
#pragma aux asm_change_ds "asm_change_ds" modify exact [ds]
void asm_change_ds(void) NEAR;
#pragma aux asm_ds_cf "asm_ds_cf" parm [ds si] value [cf]
_Bool asm_ds_cf(farptr) NEAR;
#pragma aux asm_ds_cf_clear "asm_ds_cf_clear" parm [ds si] value [cf]
_Bool asm_ds_cf_clear(farptr) NEAR;
#pragma aux asm_packed_set "asm_packed_set" value [ax cf]
unsigned long asm_packed_set(void) NEAR;
#pragma aux asm_packed_clear "asm_packed_clear" value [ax cf]
unsigned long asm_packed_clear(void) NEAR;

unsigned probe(void) NEAR {
  unsigned before = resident;
  (void)asm_io();
  unsigned after_io = resident;
  farptr p = (farptr)0x40001234UL;
  farptr r = asm_roundtrip(p);
  asm_change_ds();
  _Bool set = asm_ds_cf(p);
  _Bool clear = asm_ds_cf_clear(p);
  unsigned c_c = callee_ds(p, 0x3333);
  farptr c_result = result_ds_preserved(p);
  unsigned after = resident;
  return before == 0x6a5b && after_io == 0x6a5b && after == 0x6a5b &&
         (unsigned long)r == 0x50004567UL && set && !clear && c_c == 1 &&
         (unsigned long)c_result == 0x40001235UL &&
         asm_packed_set() == 0x1ffffUL && asm_packed_clear() == 0xffffUL;
}
#endif

#ifndef AUX_CALLERS_ONLY
unsigned long c_packed(unsigned value, unsigned flag) NEAR {
  return value | ((unsigned long)(flag & 1) << 16);
}

[[clang::ia16_loadds(resident_segment)]]
unsigned callee_ds(farptr p, unsigned extra) NEAR {
  return (unsigned long)p == 0x40001234UL && resident == 0x6a5b &&
         extra == 0x3333;
}

#pragma aux callee_ds_cf "callee_ds_cf" parm [ds si] [ax] value [cf]
[[clang::ia16_loadds(resident_segment)]]
_Bool callee_ds_cf(farptr p, unsigned flag) NEAR {
  return (unsigned long)p == 0x40001234UL && resident == 0x6a5b && flag;
}

#pragma aux callee_change_ds "callee_change_ds" modify exact [ds]
void callee_change_ds(void) NEAR {
  __asm__ __volatile__("movw %0, %%ds" : : "r"(0x6000) : "ds");
}

#pragma aux result_ds "result_ds" value [ds bx] modify exact [bx ds]
farptr result_ds(void) NEAR {
  return resident == 0x6a5b ? (farptr)0x50004567UL : (farptr)0;
}

[[clang::ia16_loadds(resident_segment)]]
farptr result_ds_preserved(farptr p) NEAR { return p + (resident == 0x6a5b ? 1 : 2); }

#pragma aux result_ds_resident "result_ds_resident" value [ds bx] modify exact [bx]
farptr result_ds_resident(void) NEAR { return (farptr)0x20004567UL; }
#endif
