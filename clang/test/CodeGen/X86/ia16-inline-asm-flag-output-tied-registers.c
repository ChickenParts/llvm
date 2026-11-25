// REQUIRES: x86-registered-target
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small \
// RUN:   -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin \
// RUN:   -fno-stack-protector -fno-split-stack -ffunction-sections \
// RUN:   -fdata-sections -fwatcom-compat -mllvm -verify-machineinstrs \
// RUN:   -S %s -o - | FileCheck %s --check-prefix=ASM
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small \
// RUN:   -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin \
// RUN:   -fno-stack-protector -fno-split-stack -ffunction-sections \
// RUN:   -fdata-sections -fwatcom-compat -mllvm -verify-machineinstrs \
// RUN:   -c %s -o %t.o
// RUN: llvm-objdump --triple=ia16-pc-msdos -d %t.o | \
// RUN:   FileCheck %s --check-prefix=OBJ

#include <stdint.h>

typedef struct {
  uint16_t cx, dx;
} rtc_pair_t;

uint16_t rtc_call_ax_ccc(uint16_t ax) {
  _Bool failed;
  __asm__ volatile("int $0x1a" : "=@ccc"(failed), "+a"(ax) : : "memory");
  return !failed;
}

uint16_t rtc_call_ccc(uint16_t ax, rtc_pair_t *regs) {
  _Bool failed;
  __asm__ volatile("int $0x1a"
                   : "=@ccc"(failed), "+a"(ax), "+c"(regs->cx), "+d"(regs->dx)
                   :
                   : "memory");
  return !failed;
}

// Check the +a case and the combined +a/+c/+d outputs. Carry must come from
// the interrupt flags, and the tied CX/DX outputs must reach their stores.
// ASM-LABEL: rtc_call_ax_ccc:
// ASM:       int $26
// ASM:       jb
// ASM:       retw
// ASM-LABEL: rtc_call_ccc:
// ASM:       int $26
// ASM:       jb
// ASM:       movw %cx,
// ASM:       movw %dx,
// ASM:       retw
// OBJ-LABEL: <rtc_call_ccc>:
// OBJ:       int $0x1a
// OBJ-NEXT:  movb $0x1, %al
// OBJ-NEXT:  jb
// OBJ:       movw %cx,
// OBJ:       movw %dx,
// OBJ:       retw
