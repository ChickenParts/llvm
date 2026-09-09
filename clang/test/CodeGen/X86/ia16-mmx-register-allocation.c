// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu pentium-mmx \
// RUN:   -ffreestanding -emit-llvm -O1 -o - %s \
// RUN:   | FileCheck %s --check-prefix=IR
// RUN: %clang -target ia16-none-elf -march=pentium-mmx -ffreestanding -O2 \
// RUN:   -c %s -o %t.o
// RUN: llvm-objdump --triple=ia16-none-elf -d %t.o | FileCheck %s --check-prefix=OBJECT

#include <mmintrin.h>

// The public wrappers must expose real MMX constraints.  A fixed-MM0 memory
// bridge would appear as three memory operands, embedded movq instructions,
// and a ~{mm0} clobber in the IR instead of allocator-visible y operands.
// IR-LABEL: define{{.*}} @add_words(
// IR-NOT: asm "movq
// IR: call addrspace(0) <1 x i64> asm "paddw $1, $0", "=y,y,0
// IR-NOT: ~{mm0}
// IR: ret
__m64 add_words(__m64 left, __m64 right) {
  return _mm_add_pi16(left, right);
}

// Keep two packed operations live in one function so register allocation, not
// a hard-coded scratch register, owns the intermediate value.
// IR-LABEL: define{{.*}} @add_then_xor(
// IR-NOT: asm "movq
// IR: call addrspace(0) <1 x i64> asm "paddw $1, $0", "=y,y,0
// IR: call addrspace(0) <1 x i64> asm "pxor $1, $0", "=y,y,0
// IR-NOT: ~{mm0}
// IR: ret
__m64 add_then_xor(__m64 left, __m64 right, __m64 mask) {
  return _mm_xor_si64(_mm_add_pi16(left, right), mask);
}

// OBJECT-LABEL: <add_words>:
// OBJECT: movq
// OBJECT: paddw
// OBJECT: movq
// OBJECT-LABEL: <add_then_xor>:
// OBJECT: paddw
// OBJECT: pxor
