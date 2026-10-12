// RUN: %clang -target armv4-unknown-windowsce -mcpu=strongarm1100 -marm -mfloat-abi=soft -ffreestanding -O0 -S -o - %s | FileCheck %s --check-prefix=CE
// RUN: %clang -target armv4-unknown-windowsce -mcpu=strongarm1100 -marm -mfloat-abi=soft -ffreestanding -O1 -S -o - %s | FileCheck %s --check-prefix=CE

unsigned long long udiv64(unsigned long long dividend,
                          unsigned long long divisor) {
  return dividend / divisor;
}

// CE-LABEL: udiv64:
// CE: cmp {{.*}}, #0
// CE: beq
// CE: bl __rt_udiv64
// CE: __brkdiv0
