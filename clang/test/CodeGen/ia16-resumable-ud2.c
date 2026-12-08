// RUN: %clang --target=ia16-pc-msdos -march=i386 -ffreestanding -O0 -fomit-frame-pointer -c %s -o %t.O0.o
// RUN: %clang --target=ia16-pc-msdos -march=i386 -ffreestanding -Oz -fomit-frame-pointer -c %s -o %t.Oz.o
// RUN: llvm-objdump -d --mattr=+16bit-mode %t.O0.o | FileCheck %s
// RUN: llvm-objdump -d --mattr=+16bit-mode %t.Oz.o | FileCheck %s
// RUN: %clang --target=ia16-pc-msdos -march=i386 -ffreestanding -O2 -S -emit-llvm %s -o - | FileCheck %s --check-prefix=IR

// CHECK-LABEL: <resume>:
// CHECK: 0f 0b{{[[:space:]]+}}ud2
// CHECK-NEXT: {{.*}}ret
// IR-LABEL: define {{.*}} @resume(
// IR: call addrspace(1) void @llvm.x86.ia16.ud2()
// IR-NEXT: ret void
void resume(void) {
  __builtin_ia16_ud2();
}

// CHECK-LABEL: <bracket>:
// CHECK: {{movb.*\$0x1|movb.*\$1}}
// CHECK: 0f 0b{{[[:space:]]+}}ud2
// CHECK: {{movb.*\$0x2|movb.*\$2}}
void bracket(volatile char *p) {
  *p = 1;
  __builtin_ia16_ud2();
  *p = 2;
}
