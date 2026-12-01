// RUN: %clang_cc1 -triple i386-unknown-none-elf -target-cpu i386 -std=gnu23 \
// RUN:   -ffreestanding -fms-extensions -O2 -S -o - %s | FileCheck %s --check-prefix=ASM
// RUN: %clang_cc1 -triple i386-unknown-none-elf -target-cpu i386 -std=gnu23 \
// RUN:   -ffreestanding -fms-extensions -Oz -S -o - %s | FileCheck %s --check-prefix=ASM
// RUN: %clang_cc1 -triple i386-unknown-none-elf -target-cpu i386 -std=gnu23 \
// RUN:   -ffreestanding -fms-extensions -mllvm -x86-asm-syntax=intel \
// RUN:   -inline-asm=intel -O2 -S -o - %s | FileCheck %s --check-prefix=INTEL
// RUN: %clang_cc1 -triple i386-unknown-none-elf -target-cpu i386 -std=gnu23 \
// RUN:   -ffreestanding -fms-extensions -O2 -emit-llvm -o - %s | FileCheck %s --check-prefix=IR
// RUN: %clang_cc1 -triple i386-unknown-none-elf -target-cpu i386 -std=gnu23 \
// RUN:   -ffreestanding -fms-extensions -O2 -emit-obj -o /dev/null %s

unsigned int __readdr(unsigned int);
void __writedr(unsigned int, unsigned int);

unsigned int read_dr0(void) { return __readdr(0); }
unsigned int read_dr1(void) { return __readdr(1); }
unsigned int read_dr2(void) { return __readdr(2); }
unsigned int read_dr3(void) { return __readdr(3); }
unsigned int read_dr6(void) { return __readdr(6); }
unsigned int read_dr7(void) { return __readdr(7); }

void write_dr0(unsigned int Value) { __writedr(0, Value); }
void write_dr1(unsigned int Value) { __writedr(1, Value); }
void write_dr2(unsigned int Value) { __writedr(2, Value); }
void write_dr3(unsigned int Value) { __writedr(3, Value); }
void write_dr6(unsigned int Value) { __writedr(6, Value); }
void write_dr7(unsigned int Value) { __writedr(7, Value); }

void arm_dr0_then_store(unsigned int *Address, unsigned int Value) {
  __writedr(0, (unsigned int)Address);
  *Address = Value;
}

// ASM-LABEL: read_dr0:
// ASM: movl %dr0, {{%e[a-z]+}}
// ASM-LABEL: read_dr1:
// ASM: movl %dr1, {{%e[a-z]+}}
// ASM-LABEL: read_dr2:
// ASM: movl %dr2, {{%e[a-z]+}}
// ASM-LABEL: read_dr3:
// ASM: movl %dr3, {{%e[a-z]+}}
// ASM-LABEL: read_dr6:
// ASM: movl %dr6, {{%e[a-z]+}}
// ASM-LABEL: read_dr7:
// ASM: movl %dr7, {{%e[a-z]+}}
// ASM-LABEL: write_dr0:
// ASM: movl {{%e[a-z]+}}, %dr0
// ASM-LABEL: write_dr1:
// ASM: movl {{%e[a-z]+}}, %dr1
// ASM-LABEL: write_dr2:
// ASM: movl {{%e[a-z]+}}, %dr2
// ASM-LABEL: write_dr3:
// ASM: movl {{%e[a-z]+}}, %dr3
// ASM-LABEL: write_dr6:
// ASM: movl {{%e[a-z]+}}, %dr6
// ASM-LABEL: write_dr7:
// ASM: movl {{%e[a-z]+}}, %dr7
// ASM-LABEL: arm_dr0_then_store:
// ASM: movl {{%e[a-z]+}}, %dr0
// ASM: movl {{%e[a-z]+}}, ({{%e[a-z]+}})
// ASM-NOT: calll __readdr
// ASM-NOT: calll __writedr

// INTEL-LABEL: read_dr0:
// INTEL: mov {{e[a-z]+}}, dr0
// INTEL-LABEL: write_dr0:
// INTEL: mov dr0, {{e[a-z]+}}

// IR-LABEL: define{{.*}} @arm_dr0_then_store(
// IR: call void asm sideeffect
// IR-SAME: ~{memory}
// IR: store i32
