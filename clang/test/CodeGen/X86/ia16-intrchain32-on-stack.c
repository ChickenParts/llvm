// REQUIRES: x86-registered-target
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=small -std=gnu23 -fwatcom-compat -I %S/../../../lib/Headers -O2 -S -emit-llvm %s -o - | FileCheck %s --check-prefix=IR --implicit-check-not=' asm '
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=large -std=gnu23 -fwatcom-compat -I %S/../../../lib/Headers -O2 -mllvm -verify-machineinstrs -S %s -o - | FileCheck %s --check-prefix=ASM
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=tiny -std=gnu23 -fwatcom-compat -I %S/../../../lib/Headers -O2 -S -o /dev/null %s
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=medium -std=gnu23 -fwatcom-compat -I %S/../../../lib/Headers -O2 -S -o /dev/null %s
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=compact -std=gnu23 -fwatcom-compat -I %S/../../../lib/Headers -O2 -S -o /dev/null %s
#include <ia16intrin.h>

_Static_assert(sizeof(ia16_realmode_regs32_t) == 38,
               "real-mode full-width image size");
_Static_assert(__builtin_offsetof(ia16_realmode_regs32_t, eax) == 0 &&
                   __builtin_offsetof(ia16_realmode_regs32_t, ebx) == 4 &&
                   __builtin_offsetof(ia16_realmode_regs32_t, ecx) == 8 &&
                   __builtin_offsetof(ia16_realmode_regs32_t, edx) == 12 &&
                   __builtin_offsetof(ia16_realmode_regs32_t, esi) == 16 &&
                   __builtin_offsetof(ia16_realmode_regs32_t, edi) == 20 &&
                   __builtin_offsetof(ia16_realmode_regs32_t, ebp) == 24 &&
                   __builtin_offsetof(ia16_realmode_regs32_t, ds) == 28 &&
                   __builtin_offsetof(ia16_realmode_regs32_t, es) == 30 &&
                   __builtin_offsetof(ia16_realmode_regs32_t, fs) == 32 &&
                   __builtin_offsetof(ia16_realmode_regs32_t, gs) == 34 &&
                   __builtin_offsetof(ia16_realmode_regs32_t, flags) == 36,
               "real-mode full-width image layout");

__attribute__((target("arch=i386,no-x87")))
void reflect(unsigned short ss, unsigned short sp,
             const unsigned short __far *words, unsigned short count,
             ia16_realmode_regs32_t __far *regs, __ia16_u32 target) {
  __ia16_intrchain32_on_stack(target, ss, sp, words, count, regs);
}

// The target and word count are runtime values in a caller-owned stack image.
// The compiler stages one private executable return record in SS.
// IR-LABEL: define{{.*}} @reflect(
// IR: alloca [64 x i16]{{.*}}addrspace(2)
// IR: call{{.*}} @llvm.x86.ia16.firmware.intrchain32.stack
// ASM-LABEL: reflect:
// ASM-NOT: lcall
// ASM: iretw
// ASM-NOT: lcall
// ASM: {{(lretw|retw)}}
