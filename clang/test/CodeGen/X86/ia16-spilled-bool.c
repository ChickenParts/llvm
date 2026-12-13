// REQUIRES: x86-registered-target
// RUN: %clang --target=ia16-pc-msdos -march=8086 -std=gnu23 -Oz -S -mllvm -verify-machineinstrs %s -o - | FileCheck %s

typedef unsigned long u32;
void kv32(const char *, u32);
void kv16(const char *, unsigned);
u32 sel(u32);

// CHECK-LABEL: probe:
// CHECK: callw kv32
// CHECK: callw kv32
// CHECK: mov{{[bw]}} {{.*}}(%bp), %{{[abcd][lx]}}
// CHECK: movb $0, %{{[abcd]h}}
// CHECK: callw kv16
void probe(u32 base, u32 kb) {
  const u32 size = kb * 1024, end = base + size;
  const bool straddle = base < 0x1000000UL && end > 0x1000000UL;
  const u32 mid = straddle ? 0x1000000UL - base - 0x800 : 0;
  kv32("b", base);
  kv32("e", end);
  kv16("s", straddle);
  sel(mid + size);
}
