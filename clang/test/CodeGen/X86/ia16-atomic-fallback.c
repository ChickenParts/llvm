// RUN: %clang --target=ia16-none-elf -march=8086 -O0 -S -o - %s | FileCheck %s --check-prefix=LIB
// RUN: %clang --target=ia16-none-elf -march=80386 -O2 -S -o - %s | FileCheck %s --check-prefix=LIB
// RUN: %clang --target=ia16-none-elf -march=80486 -O2 -S -o - %s | FileCheck %s --check-prefix=NATIVE
// RUN: %clang --target=ia16-none-elf -march=8086 -O2 -c -o %t.o %s

volatile int word;

// LIB-LABEL: fetch_add:
// LIB: callw __atomic_fetch_add_2
// NATIVE-LABEL: fetch_add:
// NATIVE: xaddw
int fetch_add(void) {
  return __atomic_fetch_add(&word, 1, __ATOMIC_SEQ_CST);
}

// LIB-LABEL: compare_exchange:
// LIB: callw __atomic_compare_exchange_2
// NATIVE-LABEL: compare_exchange:
// NATIVE: cmpxchgw
_Bool compare_exchange(int *expected, int desired) {
  return __atomic_compare_exchange_n(&word, expected, desired, 0,
                                     __ATOMIC_ACQ_REL, __ATOMIC_ACQUIRE);
}
