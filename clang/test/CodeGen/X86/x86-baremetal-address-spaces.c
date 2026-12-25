// REQUIRES: x86-registered-target
// RUN: %clang -target i386-unknown-none-elf -march=i386 -std=gnu23 -ffreestanding -O0 -S -o - %s | FileCheck %s
// RUN: %clang -target i386-unknown-none-elf -march=i386 -std=gnu23 -ffreestanding -O2 -S -o - %s | FileCheck %s
// RUN: %clang -target i386-unknown-none-elf -march=i386 -std=gnu23 -ffreestanding -Oz -S -o - %s | FileCheck %s

#define AS(N) __attribute__((address_space(N)))

unsigned read_default(const volatile unsigned short AS(0) *p) {
  // CHECK-LABEL: read_default:
  // CHECK: mov{{(w|zwl)}} (%eax), %{{e?ax}}
  return *p;
}

unsigned read_gs(const volatile unsigned short AS(256) *p) {
  // CHECK-LABEL: read_gs:
  // CHECK: mov{{(w|zwl)}} %gs:(%eax), %{{e?ax}}
  return *p;
}

unsigned read_fs(const volatile unsigned short AS(257) *p) {
  // CHECK-LABEL: read_fs:
  // CHECK: mov{{(w|zwl)}} %fs:(%eax), %{{e?ax}}
  return *p;
}

unsigned read_ss(const volatile unsigned short AS(258) *p) {
  // CHECK-LABEL: read_ss:
  // CHECK: mov{{(w|zwl)}} %ss:(%eax), %{{e?ax}}
  return *p;
}
