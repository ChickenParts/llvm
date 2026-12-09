// REQUIRES: x86-registered-target
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=small -std=gnu23 -fwatcom-compat -I %S/../../../lib/Headers -O2 -S -emit-llvm %s -o - | FileCheck %s --check-prefix=IR --implicit-check-not=' asm '
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=small -std=gnu23 -fwatcom-compat -I %S/../../../lib/Headers -O0 -mllvm -verify-machineinstrs -S %s -o - | FileCheck %s --check-prefix=ASM
#include <ia16intrin.h>

__attribute__((target("arch=i386,no-x87")))
void call_pm_stack(unsigned short ss, __ia16_u32 esp,
                   const unsigned short __far *words,
                   ia16_realmode_regs32_t __far *regs,
                   __ia16_u32 target) {
  __ia16_farcall32_on_pm_stack(target, ss, esp, words, 3, regs);
}

// IR-LABEL: define{{.*}} @call_pm_stack(
// IR: alloca [{{[0-9]+}} x i16]{{.*}}addrspace(2)
// IR: call addrspace(1) void @llvm.x86.ia16.firmware.farcall32.pm.stack(i16 %{{.*}}, i16 3)
// ASM-LABEL: call_pm_stack:
// ASM: lar
// ASM: lss
// ASM: iretw
// ASM: rep;movsw (%esi), %es:(%edi)
// ASM-NOT: lretw
