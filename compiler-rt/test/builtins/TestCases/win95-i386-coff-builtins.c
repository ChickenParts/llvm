// REQUIRES: x86-target-arch
// RUN: %clang --target=i386-w64-windows-gnu -march=i386 -mno-sse -mno-sse2 \
// RUN:   -ffreestanding -fno-stack-protector -O2 -S -o - %s | FileCheck %s

volatile unsigned long long dividend = 0x123456789abcdef0ULL;
volatile unsigned long long divisor = 0x102030405ULL;

void consume_stack(volatile unsigned char *stack_image);

__attribute__((noinline)) unsigned long long divide_64(void) {
  return dividend / divisor;
}

__attribute__((noinline)) unsigned char probe_8k_stack(void) {
  volatile unsigned char stack_image[8192];
  stack_image[0] = 0x11;
  stack_image[4096] = 0x22;
  stack_image[8191] = 0x33;
  consume_stack(stack_image);
  return (unsigned char)(stack_image[0] + stack_image[4096] +
                         stack_image[8191]);
}

// CHECK: calll ___udivdi3
// CHECK: movl $8192, %eax
// CHECK: calll __alloca
