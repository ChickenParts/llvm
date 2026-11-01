// RUN: %clang -target m68k-linux-gnu -mcpu=M68000 -O2 -mllvm -verify-machineinstrs -S %s -o - | FileCheck %s --enable-var-scope
// RUN: %clang -target m68k-linux-gnu -mcpu=M68020 -O2 -mllvm -verify-machineinstrs -S %s -o - | FileCheck %s --enable-var-scope
// RUN: %clang -target m68k-linux-gnu -mcpu=M68040 -O2 -mllvm -verify-machineinstrs -S %s -o - | FileCheck %s --enable-var-scope

struct __attribute__((scalar_storage_order("little-endian"))) little {
  unsigned value;
};

// The full source stays live as the return value, while its swapped copy is
// written to an MMIO-like volatile destination.
unsigned store_sso(unsigned x, volatile struct little *p) {
  // CHECK-LABEL: store_sso:
  // CHECK: move.l (8,%sp), [[SRC:%d0]]
  // CHECK-NEXT: move.w [[SRC]], [[LOW:%d[1-7]]]
  // CHECK-NEXT: rol.w #8, [[LOW]]
  // CHECK-NEXT: move.l [[SRC]], [[FULL:%d[1-7]]]
  // CHECK-NEXT: move.w [[LOW]], [[FULL]]
  // CHECK-NEXT: swap [[FULL]]
  // CHECK-NEXT: rol.w #8, [[FULL]]
  // CHECK: move.l [[FULL]], ({{%a[0-7]}})
  // CHECK: rts
  p->value = x;
  return x;
}

unsigned store_builtin(unsigned x, volatile unsigned *p) {
  // CHECK-LABEL: store_builtin:
  // CHECK: move.l (8,%sp), [[SRC:%d0]]
  // CHECK-NEXT: move.w [[SRC]], [[LOW:%d[1-7]]]
  // CHECK-NEXT: rol.w #8, [[LOW]]
  // CHECK-NEXT: move.l [[SRC]], [[FULL:%d[1-7]]]
  // CHECK-NEXT: move.w [[LOW]], [[FULL]]
  // CHECK-NEXT: swap [[FULL]]
  // CHECK-NEXT: rol.w #8, [[FULL]]
  // CHECK: move.l [[FULL]], ({{%a[0-7]}})
  // CHECK: rts
  *p = __builtin_bswap32(x);
  return x;
}
