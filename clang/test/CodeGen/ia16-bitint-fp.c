// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=small -std=c23 -fno-pic -fno-pie -S -o - %s | FileCheck %s --check-prefix=NEAR
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=large -std=c23 -fno-pic -fno-pie -S -o - %s | FileCheck %s --check-prefix=FAR

typedef unsigned _BitInt(128) u128;
typedef _BitInt(128) s128;

// Integer-to-float helpers use the compiler-rt TI ABI. Long double on IA16
// has the same format as double and therefore uses the DF helpers.
// NEAR-LABEL: u128_to_float:
// NEAR: callw __floatuntisf
// FAR-LABEL: u128_to_float:
// FAR: lcallw {{.*}}__floatuntisf
__attribute__((noinline)) float u128_to_float(u128 x) { return (float)x; }

// NEAR-LABEL: s128_to_float:
// NEAR: callw __floattisf
// FAR-LABEL: s128_to_float:
// FAR: lcallw {{.*}}__floattisf
__attribute__((noinline)) float s128_to_float(s128 x) { return (float)x; }

// NEAR-LABEL: u128_to_double:
// NEAR: callw __floatuntidf
// FAR-LABEL: u128_to_double:
// FAR: lcallw {{.*}}__floatuntidf
__attribute__((noinline)) double u128_to_double(u128 x) { return (double)x; }

// NEAR-LABEL: s128_to_double:
// NEAR: callw __floattidf
// FAR-LABEL: s128_to_double:
// FAR: lcallw {{.*}}__floattidf
__attribute__((noinline)) double s128_to_double(s128 x) { return (double)x; }

// NEAR-LABEL: u128_to_long_double:
// NEAR: callw __floatuntidf
// FAR-LABEL: u128_to_long_double:
// FAR: lcallw {{.*}}__floatuntidf
__attribute__((noinline)) long double u128_to_long_double(u128 x) {
  return (long double)x;
}

// NEAR-LABEL: s128_to_long_double:
// NEAR: callw __floattidf
// FAR-LABEL: s128_to_long_double:
// FAR: lcallw {{.*}}__floattidf
__attribute__((noinline)) long double s128_to_long_double(s128 x) {
  return (long double)x;
}

// NEAR-LABEL: float_to_u128:
// NEAR: callw __fixunssfti
// FAR-LABEL: float_to_u128:
// FAR: lcallw {{.*}}__fixunssfti
__attribute__((noinline)) u128 float_to_u128(float x) { return (u128)x; }

// NEAR-LABEL: float_to_s128:
// NEAR: callw __fixsfti
// FAR-LABEL: float_to_s128:
// FAR: lcallw {{.*}}__fixsfti
__attribute__((noinline)) s128 float_to_s128(float x) { return (s128)x; }

// NEAR-LABEL: double_to_u128:
// NEAR: callw __fixunsdfti
// FAR-LABEL: double_to_u128:
// FAR: lcallw {{.*}}__fixunsdfti
__attribute__((noinline)) u128 double_to_u128(double x) { return (u128)x; }

// NEAR-LABEL: double_to_s128:
// NEAR: callw __fixdfti
// FAR-LABEL: double_to_s128:
// FAR: lcallw {{.*}}__fixdfti
__attribute__((noinline)) s128 double_to_s128(double x) { return (s128)x; }

// NEAR-LABEL: long_double_to_u128:
// NEAR: callw __fixunsdfti
// FAR-LABEL: long_double_to_u128:
// FAR: lcallw {{.*}}__fixunsdfti
__attribute__((noinline)) u128 long_double_to_u128(long double x) {
  return (u128)x;
}

// NEAR-LABEL: long_double_to_s128:
// NEAR: callw __fixdfti
// FAR-LABEL: long_double_to_s128:
// FAR: lcallw {{.*}}__fixdfti
__attribute__((noinline)) s128 long_double_to_s128(long double x) {
  return (s128)x;
}
