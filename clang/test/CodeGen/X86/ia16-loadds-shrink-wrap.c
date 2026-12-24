// REQUIRES: x86-registered-target
// RUN: %clang --target=ia16-none-elf -march=8086 -mmemory-model=tiny -std=c23 -ffreestanding -Oz -S -o - %s | FileCheck %s
// RUN: %clang --target=ia16-none-elf -march=8086 -mmemory-model=small -std=c23 -ffreestanding -O2 -S -o - %s | FileCheck %s
// RUN: %clang --target=ia16-none-elf -march=8086 -mmemory-model=medium -std=c23 -ffreestanding -Oz -S -o - %s | FileCheck %s
// RUN: %clang --target=ia16-none-elf -march=8086 -mmemory-model=compact -std=c23 -ffreestanding -Oz -S -o - %s | FileCheck %s
// RUN: %clang --target=ia16-none-elf -march=8086 -mmemory-model=large -std=c23 -ffreestanding -Oz -S -o - %s | FileCheck %s
// RUN: %clang --target=ia16-pc-none-omf -march=8086 -mmemory-model=small -std=c23 -ffreestanding -Oz -S -o - %s | FileCheck %s
// RUN: %clang --target=ia16-none-elf -march=8086 -mmemory-model=small -std=c23 -ffreestanding -Oz -mllvm -enable-shrink-wrap=true -S -o - %s | FileCheck %s
// RUN: %clang --target=ia16-none-elf -march=8086 -mmemory-model=small -std=c23 -ffreestanding -Oz -DTEST_PRIVATE -S -o - %s | FileCheck %s --check-prefixes=CHECK,PRIVATE

#include <ia16intrin.h>

static volatile unsigned short ticks, key;
void press(unsigned short);
extern unsigned short resident_segment[];

[[gnu::interrupt, clang::ia16_loadds]]
void handler(ia16_interrupt_frame_ptr_t frame) {
  (void)frame;
  ++ticks;
  if (key)
    press(key);
}

// CHECK-LABEL: handler:
// CHECK-NOT: {{ticks|key}}
// CHECK: pushw %ds
// CHECK-NOT: {{ticks|key}}
// CHECK: pushw %cs
// CHECK-NEXT: popw %ds
// CHECK: ticks
// CHECK: key
// CHECK: popw %ds
// CHECK: iretw

[[gnu::interrupt, clang::ia16_loadds]]
void early_exit(ia16_interrupt_frame_ptr_t frame) {
  (void)frame;
  if (!key)
    return;
  ++ticks;
  press(key);
}

// CHECK-LABEL: early_exit:
// CHECK-NOT: {{ticks|key}}
// CHECK: pushw %ds
// CHECK-NOT: {{ticks|key}}
// CHECK: pushw %cs
// CHECK-NEXT: popw %ds
// CHECK: key
// CHECK: ticks
// CHECK: popw %ds
// CHECK: iretw

[[gnu::interrupt, clang::ia16_loadds(resident_segment)]]
void named_segment(ia16_interrupt_frame_ptr_t frame) {
  (void)frame;
  ++ticks;
  if (key)
    press(key);
}

// CHECK-LABEL: named_segment:
// CHECK-NOT: {{ticks|key}}
// CHECK: pushw %ds
// CHECK-NOT: {{ticks|key}}
// CHECK: movw ${{("resident_segment!"|resident_segment)}}@SEG16, %ax
// CHECK-NEXT: movw %ax, %ds
// CHECK: ticks
// CHECK: key
// CHECK: popw %ds
// CHECK: iretw

#ifdef TEST_PRIVATE
extern unsigned short bottom[], top[], scratch[6];

[[gnu::interrupt, clang::ia16_loadds(resident_segment),
  clang::ia16_private_stack(bottom, top, scratch, resident_segment)]]
void private_handler(ia16_interrupt_frame_ptr_t frame) {
  (void)frame;
  if (!key)
    return;
  ++ticks;
  press(key);
}

// PRIVATE-LABEL: private_handler:
// PRIVATE-NOT: {{ticks|key}}
// PRIVATE: movw $"resident_segment!"@SEG16, %ax
// PRIVATE-NEXT: movw %ax, %es
// PRIVATE-NOT: {{ticks|key}}
// PRIVATE: movw $"resident_segment!"@SEG16, %ax
// PRIVATE-NEXT: movw %ax, %ds
// PRIVATE: key
// PRIVATE: ticks
// PRIVATE: iretw
#endif
