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

unsigned short __watcall i64_after_one_short(unsigned short prefix,
                                             unsigned long long value,
                                             unsigned short tail) {
  return prefix + tail + (unsigned short)value + (unsigned short)(value >> 16) +
         (unsigned short)(value >> 32) + (unsigned short)(value >> 48);
}

unsigned short __watcall i64_after_two_shorts(unsigned short prefix0,
                                               unsigned short prefix1,
                                               unsigned long long value,
                                               unsigned short tail) {
  return prefix0 + prefix1 + tail + (unsigned short)value +
         (unsigned short)(value >> 16) + (unsigned short)(value >> 32) +
         (unsigned short)(value >> 48);
}

unsigned short __watcall i64_after_three_shorts(unsigned short prefix0,
                                                 unsigned short prefix1,
                                                 unsigned short prefix2,
                                                 unsigned long long value,
                                                 unsigned short tail) {
  return prefix0 + prefix1 + prefix2 + tail + (unsigned short)value +
         (unsigned short)(value >> 16) + (unsigned short)(value >> 32) +
         (unsigned short)(value >> 48);
}

unsigned short __watcall two_i64_arguments(unsigned long long first,
                                            unsigned long long second) {
  return (unsigned short)first + (unsigned short)(first >> 16) +
         (unsigned short)(first >> 32) + (unsigned short)(first >> 48) +
         (unsigned short)second + (unsigned short)(second >> 16) +
         (unsigned short)(second >> 32) + (unsigned short)(second >> 48);
}

unsigned short __watcall short_and_two_i64_arguments(
    unsigned short prefix, unsigned long long first,
    unsigned long long second, unsigned short tail) {
  return prefix + tail + (unsigned short)first +
         (unsigned short)(first >> 16) + (unsigned short)(first >> 32) +
         (unsigned short)(first >> 48) + (unsigned short)second +
         (unsigned short)(second >> 16) + (unsigned short)(second >> 32) +
         (unsigned short)(second >> 48);
}

// Address space 3 is IA-16's representation for __far data pointers.
typedef unsigned short __attribute__((address_space(3))) *far_data_ptr;

unsigned short __watcall far_after_short(unsigned short prefix,
                                         far_data_ptr pointer) {
  return prefix + *pointer;
}

// A small-model far pointer uses BX:CX after the scalar in AX. AX is also the
// result register, leaving DX unused by both arguments and the result. WCC
// preserves that unused register even when multiplication clobbers it.
unsigned short __watcall far_pointer_multiply(unsigned short prefix,
                                              far_data_ptr pointer) {
  unsigned short value = *pointer;
  return prefix + value * 1234u + (value + 7u) * 33u;
}

// All four scalar argument registers are in use here, so they are not saved
// around the body even when the arithmetic changes DX.
unsigned short __watcall four_scalar_args(unsigned short a, unsigned short b,
                                          unsigned short c,
                                          unsigned short d) {
  return a * b + c + d;
}

extern unsigned short __watcall external_far_after_short(unsigned short,
                                                         far_data_ptr);
unsigned short __watcall call_far_after_short(unsigned short prefix,
                                              far_data_ptr pointer) {
  return external_far_after_short(prefix, pointer);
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
// occupy consecutive stack words. Consume the original DX argument before
// reusing DX for the high word of the long argument.
// ASM: addw %dx, %ax
// ASM: movw 4(%bp), %bx
// ASM: movw 6(%bp), %dx
// ASM: addw %bx, %ax
// ASM: adcw $0, %dx
// ASM: movw 8(%bp), %bx
// ASM: addw %bx, %ax
// ASM: adcw $0, %dx
// ASM: retw $6
// WCC's four-word WatCall order is low-to-high DX, CX, BX, AX. The cast
// returns the low word in AX and makes its incoming register independently
// observable.
// ASM-LABEL: i64_argument_low:
// The preferred i64 alignment uses a realigned SS-relative local. Capture
// the incoming high words before BX becomes the aligned frame base.
// ASM: movw %ax, [[I64_HIGH_REG:%[a-z]+]]
// ASM-NEXT: movw %bx, [[I64_WORD2_REG:%[a-z]+]]
// ASM: movw [[I64_HIGH_REG]], %ss:6([[I64_BASE:%[a-z]+]])
// ASM-NEXT: movw [[I64_WORD2_REG]], %ss:4([[I64_BASE]])
// ASM-NEXT: movw %cx, %ss:2([[I64_BASE]])
// ASM-NEXT: movw %dx, %ss:([[I64_BASE]])
// ASM-NEXT: movw %ss:([[I64_BASE]]), %ax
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
// A preceding scalar makes the i64 argument atomic: all four words and the
// trailing scalar use stack slots, even though DX/BX/CX remain unoccupied.
// ASM-LABEL: i64_after_one_short:
// ASM-DAG: movw 4(%bp),
// ASM-DAG: movw 6(%bp),
// ASM-DAG: movw 8(%bp),
// ASM-DAG: movw 10(%bp),
// ASM-DAG: movw 12(%bp),
// ASM: retw $10
// ASM-LABEL: i64_after_two_shorts:
// ASM-DAG: movw 4(%bp),
// ASM-DAG: movw 6(%bp),
// ASM-DAG: movw 8(%bp),
// ASM-DAG: movw 10(%bp),
// ASM-DAG: movw 12(%bp),
// ASM: retw $10
// ASM-LABEL: i64_after_three_shorts:
// ASM-DAG: movw 4(%bp),
// ASM-DAG: movw 6(%bp),
// ASM-DAG: movw 8(%bp),
// ASM-DAG: movw 10(%bp),
// ASM-DAG: movw 12(%bp),
// ASM: retw $10
// In a two-i64 signature the first value owns DX/CX/BX/AX and the second is
// entirely stacked. A short prefix leaves too few registers, so both values
// are stacked and the trailing short follows them.
// ASM-LABEL: two_i64_arguments:
// ASM-DAG: movw %dx,
// ASM-DAG: movw %cx,
// ASM-DAG: movw %bx,
// ASM-DAG: movw %ax,
// ASM-DAG: movw 4(%bp),
// ASM-DAG: movw 6(%bp),
// ASM-DAG: movw 8(%bp),
// ASM-DAG: movw 10(%bp),
// ASM: retw $8
// ASM-LABEL: short_and_two_i64_arguments:
// ASM-DAG: movw 4(%bp),
// ASM-DAG: movw 6(%bp),
// ASM-DAG: movw 8(%bp),
// ASM-DAG: movw 10(%bp),
// ASM-DAG: movw 12(%bp),
// ASM-DAG: movw 14(%bp),
// ASM-DAG: movw 16(%bp),
// ASM-DAG: movw 18(%bp),
// ASM-DAG: movw 20(%bp),
// ASM: retw $18
// A far data pointer after one scalar uses the next complete pair BX:CX.
// WCC puts the pointer offset in BX and segment in CX; checking the entry
// saves and the call setup catches caller/callee allocation drift.
// ASM-LABEL: far_after_short:
// ASM-DAG: movw %ax, [[FAR_PREFIX:-[0-9]+\(%bp\)]]
// ASM-DAG: movw %bx, [[FAR_OFFSET:-[0-9]+\(%bp\)]]
// ASM-DAG: movw %cx, [[FAR_SEGMENT:-[0-9]+\(%bp\)]]
// The scalar-plus-far-pointer form must preserve the unused DX across MUL.
// ASM-LABEL: far_pointer_multiply:
// ASM: pushw %dx
// ASM: {{i?mulw}}
// ASM: popw %dx
// ASM: retw
// All four WatCall argument registers are assigned, so the callee does not
// preserve those registers around this body.
// ASM-LABEL: four_scalar_args:
// ASM-NOT: pushw %ax
// ASM-NOT: pushw %dx
// ASM-NOT: pushw %bx
// ASM-NOT: pushw %cx
// ASM: retw
// ASM-LABEL: call_far_after_short:
// ASM-DAG: movw %ax, [[CALL_FAR_PREFIX:-[0-9]+\(%bp\)]]
// ASM-DAG: movw %bx, [[CALL_FAR_OFFSET:-[0-9]+\(%bp\)]]
// ASM-DAG: movw %cx, [[CALL_FAR_SEGMENT:-[0-9]+\(%bp\)]]
// ASM: movw [[CALL_FAR_PREFIX]], %ax
// ASM: movw [[CALL_FAR_OFFSET]], %bx
// ASM: movw [[CALL_FAR_SEGMENT]], %cx
// ASM: callw external_far_after_short
