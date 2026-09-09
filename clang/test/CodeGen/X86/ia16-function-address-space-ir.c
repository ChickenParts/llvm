// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -mmemory-model=small -emit-llvm -o - %s | FileCheck %s --check-prefix=IR
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -mmemory-model=small -mrelocation-model static -O1 -S -o - %s | FileCheck %s --check-prefix=ASM
// Use the IA-16 driver static relocation model for assembly emission.
// Explicit code spaces survive function creation, independently of calling
// convention. A far return consumes CS:IP and stack arguments start at BP+6.

int far_cdecl(int x) __attribute__((address_space(6))) { return x; }
// IR: define{{.*}} i16 @far_cdecl({{.*}}) addrspace(6)
// ASM-LABEL: far_cdecl:
// ASM: movw 6(%bp), %ax
// ASM: lretw
int far_pascal(int x) __attribute__((address_space(6), pascal)) { return x; }
// IR: define{{.*}} x86_pascal16cc i16 @far_pascal({{.*}}) addrspace(6)
// ASM-LABEL: far_pascal:
// ASM: movw 6(%bp), %ax
// ASM: lretw $2
int far_stdcall(int x) __attribute__((address_space(6), stdcall)) { return x; }
// IR: define{{.*}} x86_stdcall16cc i16 @far_stdcall({{.*}}) addrspace(6)
// ASM-LABEL: far_stdcall:
// ASM: movw 6(%bp), %ax
// ASM: lretw $2
int far_watcall(int a, int b, int c, int d, int e)
    __attribute__((address_space(6), watcall)) { return e; }
// IR: define{{.*}} x86_watcallcc i16 @far_watcall({{.*}}) addrspace(6)
// ASM-LABEL: far_watcall:
// ASM: movw 6(%bp), %ax
// ASM: lretw $2
int near_cdecl(int x) __attribute__((address_space(5))) { return x; }
// IR: define{{.*}} i16 @near_cdecl({{.*}}) addrspace(5)
// ASM-LABEL: near_cdecl:
// ASM: movw 4(%bp), %ax
// ASM: retw
extern int far_external(int) __attribute__((address_space(6)));
int call_far(int x) { return far_external(x); }
// IR: define{{.*}} i16 @call_far({{.*}}) addrspace(1)
// IR: call addrspace(6) i16 @far_external(
// IR: declare i16 @far_external({{.*}}) addrspace(6)
// ASM-LABEL: call_far:
// ASM: lcallw {{.*}}far_external
