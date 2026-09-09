// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu pentium-mmx \
// RUN:   -ffreestanding -emit-llvm -O1 -o - %s \
// RUN:   | FileCheck %s --check-prefix=IR
// RUN: %clang -target ia16-none-elf -march=pentium-mmx -ffreestanding -O2 \
// RUN:   -S %s -o - | FileCheck %s --check-prefix=ASM

#include <mmintrin.h>

volatile double mmx_x87_sink;

// _mm_empty must lower through the target intrinsic.  Inline assembly would
// hide EMMS's implicit definitions of MM0-MM7 and ST0-ST7 from scheduling.
// IR-LABEL: define{{.*}} void @clear_mmx_state(
// IR-NOT: asm sideeffect
// IR: call addrspace(1) void @llvm.x86.mmx.emms()
// IR: ret void
// ASM-LABEL: clear_mmx_state:
// ASM: emms
// ASM: retw
void clear_mmx_state(void) { _mm_empty(); }

// The native EMMS instruction defines both the MMX and x87 stack register
// files.  Keep a sequenced volatile x87 operation after it so instruction
// scheduling cannot place x87 work in the live MMX state.
// IR-LABEL: define{{.*}} void @mmx_then_x87(
// IR: call addrspace(1) void @llvm.x86.mmx.emms()
// IR: load volatile double
// ASM-LABEL: mmx_then_x87:
// ASM: paddw
// ASM: emms
// ASM: f{{(ld|add)}}
// ASM: retw
void mmx_then_x87(__m64 *out, const __m64 *left, const __m64 *right) {
  *out = _mm_add_pi16(*left, *right);
  _mm_empty();
  mmx_x87_sink = mmx_x87_sink + 1.0;
}
