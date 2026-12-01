// RUN: %clang_cc1 -triple i386-unknown-none-elf -std=c23 -ffreestanding -Werror=unknown-attributes -emit-llvm -o - %s | FileCheck %s
#include <x86interruptintrin.h>
_Static_assert(X86_OWNED_INTERRUPT32_TABLE_STRIDE == 7, "table stride");
extern unsigned char stack_top[] __attribute__((aligned(16)));
[[clang::x86_owned_interrupt32_table(stack_top, 32, 40)]]
void vector_table(x86_owned_interrupt32_state_t *s, unsigned vector) {
  s->eax = vector;
}
// CHECK: define{{.*}} @vector_table(ptr{{.*}}, i32{{.*}}) #[[ATTR:[0-9]+]]
// CHECK: attributes #[[ATTR]] = {{.*}}"x86-owned-interrupt32-vector-table"
