// REQUIRES: x86-registered-target
// RUN: %clang --target=ia16-pc-msdos -S -O0 -fno-inline -mllvm -verify-machineinstrs %s -o - | FileCheck %s --check-prefix=ASM

unsigned long __watcall one_long(unsigned long a) { return a; }
unsigned long __watcall two_longs(unsigned long a, unsigned long b) {
  return a + b;
}

// WCC packs a 32-bit value into the first completely free register pair.
// The scalar after it fills the still-free DX register.
unsigned long __watcall short_long_short(unsigned short a, unsigned long b,
                                         unsigned short c) {
  return a + b + c;
}

// AX:DX is occupied by the first two scalars, and BX is occupied by the
// third. With no complete pair available, the long and the remaining scalar
// use the stack.
unsigned long __watcall three_shorts_long_short(
    unsigned short a, unsigned short b, unsigned short c, unsigned long d,
    unsigned short e) {
  return a + b + c + d + e;
}

unsigned short __watcall i64_argument_low(unsigned long long a) {
  return (unsigned short)a;
}

unsigned long long __watcall i64_return_constant(void) {
  return 0x0123456789abcdefULL;
}

extern unsigned long long __watcall i64_returned_by_call(void);
unsigned short __watcall i64_call_result_low(void) {
  return (unsigned short)i64_returned_by_call();
}

// ASM-LABEL: one_long:
// ASM-DAG: movw %dx, [[ONE_HIGH:-[0-9]+\(%bp\)]]
// ASM-DAG: movw %ax, [[ONE_LOW:-[0-9]+\(%bp\)]]
// ASM-LABEL: two_longs:
// ASM-DAG: movw %dx, [[TWO_HIGH:-[0-9]+\(%bp\)]]
// ASM-DAG: movw %ax, [[TWO_LOW:-[0-9]+\(%bp\)]]
// ASM-DAG: movw %cx, [[TWO_HIGH_2:-[0-9]+\(%bp\)]]
// ASM-DAG: movw %bx, [[TWO_LOW_2:-[0-9]+\(%bp\)]]
// ASM-LABEL: short_long_short:
// ASM: movw %ax, [[ARG0:-[0-9]+\(%bp\)]]
// The generated prologue stores the legalized i32 words high word first.
// ASM-NEXT: movw %cx, [[ARG1:-[0-9]+\(%bp\)]]
// ASM-NEXT: movw %bx, [[ARG2:-[0-9]+\(%bp\)]]
// ASM-NEXT: movw %dx, [[ARG3:-[0-9]+\(%bp\)]]
// ASM-LABEL: three_shorts_long_short:
// The first three scalars remain in registers; the long and trailing scalar
// occupy consecutive stack words.
// ASM: movw %ax, [[ARG5:-[0-9]+\(%bp\)]]
// ASM: movw %dx, [[ARG6:-[0-9]+\(%bp\)]]
// ASM: movw %bx, [[ARG7:-[0-9]+\(%bp\)]]
// ASM: movw 4(%bp), %cx
// ASM: movw 6(%bp), %dx
// ASM: movw 8(%bp), %cx
// ASM: retw $6
// WCC's four-word WatCall order is low-to-high DX, CX, BX, AX. The cast
// returns the low word in AX and makes its incoming register independently
// observable.
// ASM-LABEL: i64_argument_low:
// ASM-DAG: movw %dx, [[I64_LOW:-[0-9]+\(%bp\)]]
// ASM-DAG: movw %cx, [[I64_WORD1:-[0-9]+\(%bp\)]]
// ASM-DAG: movw %bx, [[I64_WORD2:-[0-9]+\(%bp\)]]
// ASM-DAG: movw %ax, [[I64_HIGH:-[0-9]+\(%bp\)]]
// ASM: movw [[I64_LOW]], %ax
// The returned constant independently pins low-to-high return order. For
// 0x0123456789abcdef, WCC returns AX=0123, BX=4567, CX=89ab, DX=cdef.
// ASM-LABEL: i64_return_constant:
// ASM: movw $-12817, %dx
// ASM-NEXT: movw $-30293, %cx
// ASM-NEXT: movw $17767, %bx
// ASM-NEXT: movw $291, %ax
// ASM-NEXT: popw %bp
// ASM-NEXT: retw
// ASM-LABEL: i64_call_result_low:
// ASM: callw i64_returned_by_call
// ASM-NEXT: movw %dx, [[I64_CALL_LOW:-[0-9]+\(%bp\)]]
// ASM-NEXT: movw [[I64_CALL_LOW]], %ax
