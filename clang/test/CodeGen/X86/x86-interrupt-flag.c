// RUN: %clang --target=i386-pc-msdos -march=i386 -ffreestanding -O2 -fomit-frame-pointer -c %s -o %t.dos.o
// RUN: llvm-objdump -d %t.dos.o | FileCheck %s
// RUN: %clang --target=i386-unknown-none-elf -march=i386 -ffreestanding -O0 -fomit-frame-pointer -c %s -o %t.elf.o
// RUN: llvm-objdump -d %t.elf.o | FileCheck %s
// RUN: %clang --target=x86_64-unknown-none-elf -ffreestanding -Oz -fomit-frame-pointer -c %s -o %t.x64.o
// RUN: llvm-objdump -d %t.x64.o | FileCheck %s

#include <x86systemintrin.h>

// CHECK-LABEL: <clear_if>:
// CHECK-NEXT: {{.*}} fa {{[[:space:]]*}}cli
// CHECK-NEXT: {{.*}} c3 {{[[:space:]]*}}ret
void clear_if(void) { __builtin_x86_cli(); }

// CHECK-LABEL: <set_if>:
// CHECK-NEXT: {{.*}} fb {{[[:space:]]*}}sti
// CHECK-NEXT: {{.*}} c3 {{[[:space:]]*}}ret
void set_if(void) { __builtin_x86_sti(); }

// CHECK-LABEL: <clear_if_wrapper>:
// CHECK-NEXT: {{.*}} fa {{[[:space:]]*}}cli
// CHECK-NEXT: {{.*}} c3 {{[[:space:]]*}}ret
void clear_if_wrapper(void) { x86_cli(); }

// CHECK-LABEL: <set_if_wrapper>:
// CHECK-NEXT: {{.*}} fb {{[[:space:]]*}}sti
// CHECK-NEXT: {{.*}} c3 {{[[:space:]]*}}ret
void set_if_wrapper(void) { x86_sti(); }
