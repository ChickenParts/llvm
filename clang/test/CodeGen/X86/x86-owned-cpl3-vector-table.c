// RUN: %clang_cc1 -triple i386-unknown-none-elf -std=c23 -ffreestanding -emit-llvm -o - %s | FileCheck %s --check-prefix=IR
// RUN: %clang_cc1 -triple i386-unknown-none-elf -std=c23 -ffreestanding -mrelocation-model static -O2 -S -o - %s | FileCheck %s --check-prefix=ASM
// REQUIRES: x86-registered-target

#include <x86interruptintrin.h>

_Static_assert(X86_OWNED_CPL3_INTERRUPT32_TABLE_STRIDE == 7,
               "CPL3 vector table stride");
_Static_assert(X86_OWNED_CPL3_INTERRUPT32_TABLE_ENTRIES == 256,
               "CPL3 vector table bound");

[[clang::x86_owned_cpl3_interrupt32_table(32, 40)]]
void cpl3_vector_table(x86_owned_cpl3_interrupt32_state_t *state,
                       unsigned int vector) {
  state->eax = vector;
}

[[clang::x86_owned_cpl3_interrupt32_table(32, 40, 48)]]
void cpl3_vector_table_stack16(x86_owned_cpl3_interrupt32_state_t *state,
                               unsigned int vector) {
  state->ebx = vector;
}

// IR-LABEL: define dso_local void @cpl3_vector_table(ptr{{.*}}, i32{{.*}}) #[[ATTR:[0-9]+]]
// IR: attributes #[[ATTR]] = {{.*}}"x86-owned-cpl3-interrupt32-vector-table"{{.*}}"x86-owned-cpl3-interrupt32-data-selector"="32"{{.*}}"x86-owned-cpl3-interrupt32-extra-selector"="40"
// IR-LABEL: define dso_local void @cpl3_vector_table_stack16(ptr{{.*}}, i32{{.*}}) #[[ATTR16:[0-9]+]]
// IR: attributes #[[ATTR16]] = {{.*}}"x86-owned-cpl3-interrupt32-vector-table"{{.*}}"x86-owned-cpl3-interrupt32-return-stack"="48"

// Each entry consists of push imm8 (two bytes) and jmp rel32 (five bytes).
// The common bridge consumes the sign-extended tag as an unsigned vector.
// ASM-LABEL: cpl3_vector_table:
// ASM-NEXT: .byte 106
// ASM-NEXT: .byte 0
// ASM-NEXT: .byte 233
// ASM-NEXT: .long {{.*}}-{{.*}}
// ASM-COUNT-254: .byte 106
// ASM-NEXT: .byte 106
// ASM-NEXT: .byte 255
// ASM-NEXT: .byte 233
// ASM-LABEL: cpl3_vector_table_stack16:
// ASM-NEXT: .byte 106
// ASM-NEXT: .byte 0
// ASM-NEXT: .byte 233
// ASM-NEXT: .long {{.*}}-{{.*}}
// ASM-COUNT-254: .byte 106
// ASM-NEXT: .byte 106
// ASM-NEXT: .byte 255
// ASM-NEXT: .byte 233
