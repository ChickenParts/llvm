// RUN: split-file %s %t
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80586 -O2 -S \
// RUN:   %t/positive.c -o - | FileCheck %s --check-prefix=ASM
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80586 -fsyntax-only %t/positive.c
// RUN: not %clang_cc1 -triple ia16-none-elf -target-cpu 80586 \
// RUN:   -fsyntax-only %t/negative-y.c 2>&1 \
// RUN:   | FileCheck %s --check-prefix=ERR-Y
// RUN: not %clang_cc1 -triple ia16-none-elf -target-cpu 80586 \
// RUN:   -fsyntax-only %t/negative-ym.c 2>&1 \
// RUN:   | FileCheck %s --check-prefix=ERR-YM

// ASM-LABEL: copy_y:
// ASM-NOT: %e{{(ax|bx|cx|dx|si|di|bp|sp)}}
// ASM: movq
// ASM-NOT: %e{{(ax|bx|cx|dx|si|di|bp|sp)}}
// ASM-LABEL: copy_ym:
// ASM-NOT: %e{{(ax|bx|cx|dx|si|di|bp|sp)}}
// ASM: movq
// ASM-NOT: %e{{(ax|bx|cx|dx|si|di|bp|sp)}}

// ERR-Y: error: invalid output size for constraint '=y'
// ERR-YM: error: invalid output size for constraint '=Ym'

//--- positive.c
typedef long long __m64 __attribute__((vector_size(8), aligned(2)));

__attribute__((target("mmx"))) __m64 copy_y(__m64 value) {
  __m64 result;
  __asm__("movq %1, %0" : "=y"(result) : "y"(value));
  return result;
}

__attribute__((target("mmx"))) __m64 copy_ym(__m64 value) {
  __m64 result;
  __asm__("movq %1, %0" : "=Ym"(result) : "Ym"(value));
  return result;
}

//--- negative-y.c
typedef long long __m64 __attribute__((vector_size(8), aligned(2)));

__m64 reject_y(__m64 value) {
  __m64 result;
  __asm__("movq %1, %0" : "=y"(result) : "y"(value));
  return result;
}

//--- negative-ym.c
typedef long long __m64 __attribute__((vector_size(8), aligned(2)));

__m64 reject_ym(__m64 value) {
  __m64 result;
  __asm__("movq %1, %0" : "=Ym"(result) : "Ym"(value));
  return result;
}
