// REQUIRES: x86-registered-target
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=small -std=gnu23 -fwatcom-compat -I %S/../../../lib/Headers -O2 -S -emit-llvm %s -o - | FileCheck %s --check-prefix=IR --implicit-check-not=' asm '
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=small -std=gnu23 -fwatcom-compat -I %S/../../../lib/Headers -O0 -mllvm -verify-machineinstrs -S %s -o - | FileCheck %s --check-prefix=ASM
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=large -std=gnu23 -fwatcom-compat -I %S/../../../lib/Headers -Oz -mllvm -verify-machineinstrs -S %s -o /dev/null
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=tiny -std=gnu23 -fwatcom-compat -I %S/../../../lib/Headers -O2 -S -o /dev/null %s
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=medium -std=gnu23 -fwatcom-compat -I %S/../../../lib/Headers -O2 -S -o /dev/null %s
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=compact -std=gnu23 -fwatcom-compat -I %S/../../../lib/Headers -O2 -S -o /dev/null %s
#include <ia16intrin.h>

__attribute__((target("arch=i386,no-x87")))
void call_words(unsigned short ss, unsigned short sp,
                const unsigned short __far *words, unsigned short count,
                ia16_realmode_regs32_t __far *regs, __ia16_u32 target) {
  __ia16_farcall32_on_stack(target, ss, sp, words, count, regs);
}

__attribute__((target("arch=i386,no-x87")))
void call_no_words(unsigned short ss, unsigned short sp,
                   ia16_realmode_regs32_t __far *regs, __ia16_u32 target) {
  __ia16_farcall32_on_stack(target, ss, sp, 0, 0, regs);
}

// IR-LABEL: define{{.*}} @call_words(
// IR: alloca [64 x i16]{{.*}}addrspace(2)
// IR: call{{.*}} @llvm.x86.ia16.firmware.farcall32.stack
// ASM-LABEL: call_words:
// ASM: iretw
