// RUN: %clang -target armv4-unknown-windowsce -mcpu=strongarm1100 -marm -mfloat-abi=soft -ffreestanding -O0 -S -o - %s | FileCheck %s --check-prefix=CE-O0
// RUN: %clang -target armv4-unknown-windowsce -mcpu=strongarm1100 -marm -mfloat-abi=soft -ffreestanding -O1 -S -o - %s | FileCheck %s --check-prefix=CE-O1
// RUN: %clang -target armv4-unknown-windowsce -mcpu=strongarm1100 -marm -mfloat-abi=soft -ffreestanding -O0 -c -o %t.O0.obj %s
// RUN: llvm-objdump --mcpu=strongarm1100 -d %t.O0.obj | FileCheck %s --check-prefix=CE-OBJ
// RUN: %clang -target armv4-unknown-windowsce -mcpu=strongarm1100 -marm -mfloat-abi=soft -ffreestanding -O1 -c -o %t.O1.obj %s
// RUN: llvm-objdump --mcpu=strongarm1100 -d %t.O1.obj | FileCheck %s --check-prefix=CE-OBJ

unsigned long long udiv64(unsigned long long dividend,
                          unsigned long long divisor) {
  return dividend / divisor;
}

// O0 keeps the explicit compare; O1 folds the zero test into a flag-setting OR.
// CE-O0-LABEL: udiv64:
// CE-O0: cmp {{.*}}, #0
// CE-O0: beq
// CE-O0: bl __rt_udiv64
// CE-O0: __brkdiv0
// CE-O1-LABEL: udiv64:
// CE-O1: orrs
// CE-O1: beq
// CE-O1: bl __rt_udiv64
// CE-O1: __brkdiv0

// The Windows CE trap is UDF #249 in the A32 undefined-instruction space.
// Verify that ordinary object emission preserves its exact instruction word.
// CE-OBJ-LABEL: <udiv64>:
// CE-OBJ: e7f00ff9
