// RUN: %clang -target ia16-none-elf -march=80586 -mmmx -O2 -S %s -o - \
// RUN:   | FileCheck %s --check-prefix=ASM
// RUN: %clang -target ia16-none-elf -march=80586 -mmmx -E -dM %s \
// RUN:   | FileCheck %s --check-prefix=MACROS
// RUN: %clang -target ia16-none-elf -march=80586 -mmmx -### -c %s 2>&1 \
// RUN:   | FileCheck %s --check-prefix=DRIVER

// ASM-LABEL: add_words:
// ASM-NOT: %e{{(ax|bx|cx|dx|si|di|bp|sp)}}
// ASM: movq
// ASM-NOT: %e{{(ax|bx|cx|dx|si|di|bp|sp)}}
// ASM: paddw
// ASM-NOT: %e{{(ax|bx|cx|dx|si|di|bp|sp)}}
// ASM: movq
// ASM-NOT: %e{{(ax|bx|cx|dx|si|di|bp|sp)}}
// ASM: emms
// ASM-NOT: %e{{(ax|bx|cx|dx|si|di|bp|sp)}}

// MACROS-DAG: #define __i586__ 1
// MACROS-DAG: #define __pentium__ 1
// MACROS-DAG: #define __MMX__ 1

// DRIVER: "-target-cpu" "80586"
// DRIVER: "-target-feature" "+mmx"

typedef unsigned long long u64;

void add_words(u64 *destination, const u64 *left, const u64 *right) {
  __asm__ volatile(
      "movq %1, %%mm0\n\t"
      "paddw %2, %%mm0\n\t"
      "movq %%mm0, %0\n\t"
      "emms"
      : "=m"(*destination)
      : "m"(*left), "m"(*right)
      : "mm0", "memory");
}
