// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -std=gnu23 -ffreestanding \
// RUN:   -fsyntax-only %s
// RUN: not %clang_cc1 -triple i386-none-elf -std=gnu23 -ffreestanding \
// RUN:   -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=I386

void ia16_segment_clobber(void) {
  __asm__ volatile("" ::: "es");
}

// I386: error: unknown register name 'es' in asm
