// REQUIRES: x86-registered-target
// RUN: %clang --target=i386-unknown-none-elf -march=i386 -ffreestanding -O2 -S -mllvm -verify-machineinstrs %s -o - | FileCheck %s
// RUN: %clang --target=i386-unknown-none-elf -march=i386 -m16 -ffreestanding -O2 -S -mllvm -verify-machineinstrs %s -o - | FileCheck %s

#include <x86contextintrin.h>

_Static_assert(sizeof(x86_descriptor_table_t) == 6, "hardware table image");
_Static_assert(__builtin_offsetof(x86_descriptor_table_t, base) == 2, "base");

extern int visible;
void paging(unsigned long control, unsigned long directory, const void *page) {
  visible = 11;
  x86_write_cr3(directory);
  visible = 22;
  x86_write_cr0(control);
  x86_invlpg(page);
}
// CHECK-LABEL: paging:
// CHECK: movl $11, visible
// CHECK: movl {{.*}}, %cr3
// CHECK: movl $22, visible
// CHECK: movl {{.*}}, %cr0
// CHECK: invlpg

unsigned long paging_state(void) { return x86_read_cr2() ^ x86_read_cr3(); }
// CHECK-LABEL: paging_state:
// CHECK: movl %cr2,
// CHECK: movl %cr3,

void optional_control(unsigned long cr4) { x86_write_cr4(cr4); }
// CHECK-LABEL: optional_control:
// CHECK: movl {{.*}}, %cr4

void tables(x86_descriptor_table_t *gdt, x86_descriptor_table_t *idt) {
  x86_sgdt(gdt);
  x86_sidt(idt);
  x86_lgdt(gdt);
  x86_lidt(idt);
}
// CHECK-LABEL: tables:
// CHECK: sgdtl
// CHECK: sidtl
// CHECK: lgdtl
// CHECK: lidtl

unsigned short msw(unsigned short value) {
  x86_lmsw(value);
  return x86_smsw();
}
// CHECK-LABEL: msw:
// CHECK: lmsww
// CHECK: smsw

unsigned int debug(unsigned int value) {
  x86_write_dr(0, value);
  return x86_read_dr(0);
}
// CHECK-LABEL: debug:
// CHECK: movl {{.*}}, %dr0
// CHECK: movl %dr0,
