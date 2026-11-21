// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -ffunction-sections -fwatcom-compat -S -emit-llvm -o - %s | FileCheck %s --check-prefix=IR
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -Oz -fomit-frame-pointer -ffreestanding -fno-builtin -fno-stack-protector -ffunction-sections -fwatcom-compat -S -o - %s | FileCheck %s --check-prefix=ASM

volatile int sink;
[[gnu::noinline]] static int f(int a, int b) { sink = a; return b + sink; }
int g(int a, int b) { return f(a + 1, b) + f(b, a); }

// IR: call fastcc addrspace(1) i16 @f(
// IR: define internal fastcc i16 @f(i16 noundef %a, i16 noundef %b)

// The two parameters arrive in AX and DX, with no stack-frame loads.
// ASM-LABEL: f:
// ASM-NOT:   (%bp)
// ASM:       movw %ax, {{.*}}_sink
// ASM:       addw _sink, %dx
// ASM:       movw %dx, %ax
// ASM:       retw
