// RUN: %clang_cc1 -std=gnu89 -verify=DEFAULT %s
// RUN: %clang_cc1 -std=gnu89 -fgnu-lvalue-casts -verify=CAST %s
// RUN: %clang_cc1 -std=gnu89 -fno-gnu-conditional-lvalues -verify=OFF %s
// RUN: %clang_cc1 -std=gnu11 -fgnu-conditional-lvalues -DTEST_ENABLED -verify=ON %s

struct OneBit {
  unsigned long before : 3;
  unsigned long value : 1;
  unsigned long after : 3;
  int plain;
  volatile int volatile_plain;
};

struct TwoBits {
  unsigned long before : 3;
  unsigned long value : 2;
  unsigned long after : 3;
  int plain;
  volatile int volatile_plain;
};

struct Pair { int value; };

#ifndef TEST_ENABLED
void disabled(int choose, struct OneBit *one, struct TwoBits *two,
              unsigned long value) {
  (choose ? one->value : two->value) = value; // DEFAULT-error {{expression is not assignable}} CAST-error {{expression is not assignable}} OFF-error {{expression is not assignable}}
}
#else
void enabled(int choose, struct OneBit *one, struct TwoBits *two,
             unsigned long value, volatile int *volatile_a,
             volatile int *volatile_b, int *a, int *b, unsigned int *u,
             const int *ca, const int *cb, struct Pair *p, struct Pair *q,
             int **pointer_a, int **pointer_b) {
  // Matching scalar arms are assignable; bitfield widths remain distinct.
  (choose ? one->value : two->value) = value;
  (choose ? one->plain : two->plain) = (int)value;
  (choose ? *volatile_a : *volatile_b) = (int)value;

  int array[2];
  (choose ? *pointer_a : *pointer_b) = array;
  extern int function(void);
  int (**function_a)(void);
  int (**function_b)(void);
  (choose ? *function_a : *function_b) = function;

  (choose ? *ca : *cb) = 1; // ON-error {{read-only variable is not assignable}}
  (choose ? *ca : *a) = 1; // ON-error {{expression is not assignable}}
  (choose ? *a : *u) = 1; // ON-error {{expression is not assignable}}
  (choose ? *a : 1) = 1; // ON-error {{expression is not assignable}}
  (choose ? (int)one->plain : (int)two->plain) = 1; // ON-error {{expression is not assignable}}
  (choose ? *p : *q) = *p; // ON-error {{expression is not assignable}}

  (choose ? one->plain : two->plain) += 1; // ON-error {{expression is not assignable}}
  ++(choose ? one->plain : two->plain); // ON-error {{expression is not assignable}}
  (void)&(choose ? one->plain : two->plain); // ON-error {{cannot take the address of an rvalue of type 'int'}}
  (choose ?: one->plain) = 1; // ON-error {{expression is not assignable}}
}

void reject_atomic(int choose, _Atomic(int) *a, _Atomic(int) *b) {
  (choose ? *a : *b) = 1; // ON-error {{expression is not assignable}}
}
#endif
