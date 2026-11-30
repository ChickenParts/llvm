// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=small \
// RUN:   -mia16-far-runtime -Oz -ffreestanding -fno-builtin -c %s -o %t.far.o
// RUN: llvm-readobj --relocations %t.far.o | FileCheck %s --check-prefix=FAR
// RUN: llvm-readobj --relocations %t.far.o | FileCheck %s --check-prefix=FAR-NO-NEAR
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=small \
// RUN:   -Oz -ffreestanding -fno-builtin -c %s -o %t.near.o
// RUN: llvm-readobj --relocations %t.near.o | FileCheck %s --check-prefix=NEAR
// RUN: llvm-readobj --relocations %t.near.o | FileCheck %s --check-prefix=NEAR-NO-FAR

typedef unsigned long uint32_t;
typedef signed long int32_t;
typedef unsigned short uint16_t;
typedef unsigned long long uint64_t;
typedef signed long long int64_t;

uint32_t shift_right(uint32_t value, uint16_t count) {
  return value >> count;
}

uint32_t shift_left(uint32_t value, uint16_t count) {
  return value << count;
}

int32_t shift_right_signed(int32_t value, uint16_t count) {
  return value >> count;
}

int32_t divide_signed(int32_t lhs, int32_t rhs) { return lhs / rhs; }

uint32_t remainder_unsigned(uint32_t lhs, uint32_t rhs) { return lhs % rhs; }

uint64_t multiply_wide(uint64_t lhs, uint64_t rhs) { return lhs * rhs; }

uint64_t shift_left_wide(uint64_t value, uint16_t count) {
  return value << count;
}

uint64_t shift_right_wide(uint64_t value, uint16_t count) {
  return value >> count;
}

int64_t shift_right_signed_wide(int64_t value, uint16_t count) {
  return value >> count;
}

int64_t divide_signed_wide(int64_t lhs, int64_t rhs) { return lhs / rhs; }

uint64_t remainder_unsigned_wide(uint64_t lhs, uint64_t rhs) {
  return lhs % rhs;
}

// FAR: R_386_16 __lshrsi3
// FAR: R_386_16 __ashlsi3
// FAR: R_386_16 __ashrsi3
// FAR: R_386_16 __divsi3
// FAR: R_386_16 __umodsi3
// FAR: R_386_16 __muldi3
// FAR: R_386_16 __ashldi3
// FAR: R_386_16 __lshrdi3
// FAR: R_386_16 __ashrdi3
// FAR: R_386_16 __divdi3
// FAR: R_386_16 __umoddi3
// FAR-NOT: R_386_PC16 __lshrsi3
// FAR-NOT: R_386_PC16 __ashlsi3
// FAR-NOT: R_386_PC16 __ashrsi3
// FAR-NOT: R_386_PC16 __divsi3
// FAR-NOT: R_386_PC16 __umodsi3
// FAR-NOT: R_386_PC16 __muldi3
// FAR-NOT: R_386_PC16 __ashldi3
// FAR-NOT: R_386_PC16 __lshrdi3
// FAR-NOT: R_386_PC16 __ashrdi3
// FAR-NOT: R_386_PC16 __divdi3
// FAR-NOT: R_386_PC16 __umoddi3
// NEAR: R_386_PC16 __lshrsi3
// NEAR: R_386_PC16 __ashlsi3
// NEAR: R_386_PC16 __ashrsi3
// NEAR: R_386_PC16 __divsi3
// NEAR: R_386_PC16 __umodsi3
// NEAR: R_386_PC16 __muldi3
// NEAR: R_386_PC16 __ashldi3
// NEAR: R_386_PC16 __lshrdi3
// NEAR: R_386_PC16 __ashrdi3
// NEAR: R_386_PC16 __divdi3
// NEAR: R_386_PC16 __umoddi3
// FAR-NO-NEAR-NOT: R_386_PC16
// NEAR-NO-FAR-NOT: R_386_SUB16
// NEAR-NO-FAR-NOT: R_386_SEG16
