// REQUIRES: x86-registered-target
// RUN: %clang --target=ia16-none-elf -march=8086 -mmemory-model=tiny \
// RUN:   -std=gnu23 -Oz -ffreestanding -fno-builtin -fno-stack-protector \
// RUN:   -fno-split-stack -fomit-frame-pointer -S -o - %s | FileCheck %s --check-prefix=ASM
// RUN: %clang --target=ia16-none-elf -march=8086 -mmemory-model=small \
// RUN:   -std=gnu23 -Oz -ffreestanding -fno-builtin -fno-stack-protector \
// RUN:   -fno-split-stack -fomit-frame-pointer -S -o - %s | FileCheck %s --check-prefixes=ASM,SMALL
// RUN: %clang --target=ia16-none-elf -march=8086 -mmemory-model=compact \
// RUN:   -std=gnu23 -Oz -ffreestanding -fno-builtin -fno-stack-protector \
// RUN:   -fno-split-stack -fomit-frame-pointer -S -o - %s | FileCheck %s --check-prefix=ASM
// RUN: %clang --target=ia16-none-elf -march=8086 -mmemory-model=medium \
// RUN:   -std=gnu23 -Oz -ffreestanding -fno-builtin -fno-stack-protector \
// RUN:   -fno-split-stack -fomit-frame-pointer -S -o - %s | FileCheck %s --check-prefix=ASM
// RUN: %clang --target=ia16-none-elf -march=8086 -mmemory-model=large \
// RUN:   -std=gnu23 -Oz -ffreestanding -fno-builtin -fno-stack-protector \
// RUN:   -fno-split-stack -fomit-frame-pointer -S -o - %s | FileCheck %s --check-prefix=ASM

typedef unsigned char u8;
typedef unsigned short u16;
typedef unsigned long u32;

typedef struct {
  u16 ax;
  u16 bx;
  u16 cx;
  u16 dx;
  u16 si;
  u16 di;
} dpl_t;

volatile u16 g_code;
volatile u8 g_class, g_locus;
volatile u16 g_di;

u16 far_members(const dpl_t __far *dpl) {
  u16 sum = dpl->ax;
  sum += (u8)(dpl->bx >> 8);
  sum += (u8)(dpl->cx >> 8);
  sum += dpl->di;
  return sum;
}

void set_error(const dpl_t __far *dpl) {
  g_code = dpl->ax;
  g_class = (u8)(dpl->bx >> 8);
  g_locus = (u8)(dpl->cx >> 8);
  g_di = dpl->di;
}

u16 far_members_after_call(const volatile dpl_t __far *dpl,
                           void (*call)(void)) {
  u16 ax = dpl->ax;
  call();
  return ax + dpl->bx;
}

u16 far_members_after_es_clobber(const volatile dpl_t __far *dpl) {
  u16 ax = dpl->ax;
  __asm__ volatile("" ::: "es");
  return ax + dpl->bx;
}

u32 far_volatile_load(const volatile u32 __far *p) { return *p; }

void far_volatile_store(volatile u32 __far *p, u32 value) { *p = value; }

u16 huge_members(const volatile dpl_t __huge *dpl) {
  return dpl->ax + dpl->bx;
}

// AS3 field addresses stay in one segment and use 16-bit displacements.
// Keep ES loaded across ordinary memory operations.
// ASM-LABEL: far_members:
// ASM: movw {{.*}}, %es
// ASM: movw %es:(%{{[a-z]+}}), %{{[a-z]+}}
// ASM-NOT: movw {{.*}}, %es
// ASM: movb %es:3(%{{[a-z]+}}), %{{[a-z]+}}
// ASM-NOT: movw {{.*}}, %es
// ASM: movb %es:5(%{{[a-z]+}}), %{{[a-z]+}}
// ASM-NOT: movw {{.*}}, %es
// ASM: movw %es:10(%{{[a-z]+}}), %{{[a-z]+}}

// Keep the original global-store reproducer intact. Small-model globals use
// the default near data segment, so the far-member reads can share ES.
// SMALL-LABEL: set_error:
// SMALL: movw {{.*}}, %es
// SMALL: movw %es:(%{{[a-z]+}}), %{{[a-z]+}}
// SMALL-NOT: movw {{.*}}, %es
// SMALL: movb %es:3(%{{[a-z]+}}), %{{[a-z]+}}
// SMALL-NOT: movw {{.*}}, %es
// SMALL: movb %es:5(%{{[a-z]+}}), %{{[a-z]+}}
// SMALL-NOT: movw {{.*}}, %es
// SMALL: movw %es:10(%{{[a-z]+}}), %{{[a-z]+}}

// Calls and explicit ES clobbers invalidate the cached segment value.
// ASM-LABEL: far_members_after_call:
// ASM: movw {{.*}}, %es
// ASM: %es:(
// ASM: {{(l)?}}callw
// ASM: movw {{.*}}, %es
// ASM: %es:2(
// ASM-LABEL: far_members_after_es_clobber:
// ASM: movw {{.*}}, %es
// ASM: %es:(
// ASM: #APP
// ASM: #NO_APP
// ASM: movw {{.*}}, %es
// ASM: %es:2(

// Split volatile wide accesses must remain ordered and use one segment base.
// ASM-LABEL: far_volatile_load:
// ASM: movw {{.*}}, %es
// ASM: movw %es:(%{{[a-z]+}}), %{{[a-z]+}}
// ASM: movw %es:2(%{{[a-z]+}}), %{{[a-z]+}}
// ASM-LABEL: far_volatile_store:
// ASM: movw {{.*}}, %es
// ASM: movw %{{[a-z]+}}, %es:(%{{[a-z]+}})
// ASM: movw %{{[a-z]+}}, %es:2(%{{[a-z]+}})

// AS4 is linear and must retain the carry into the segment component.
// ASM-LABEL: huge_members:
// ASM: adcw
// ASM: movw {{.*}}, %es
// ASM: %es:(
