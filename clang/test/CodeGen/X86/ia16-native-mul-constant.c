// REQUIRES: x86-registered-target
// RUN: %clang --target=ia16-pc-msdos -march=i386 -mmemory-model=tiny -ffreestanding -O1 -S %s -o - | FileCheck %s --check-prefix=I386
// RUN: %clang --target=ia16-pc-msdos -march=i386 -mmemory-model=tiny -ffreestanding -O2 -S %s -o - | FileCheck %s --check-prefix=I386
// RUN: %clang --target=ia16-pc-msdos -march=i386 -mmemory-model=tiny -ffreestanding -Os -S %s -o - | FileCheck %s --check-prefix=I386
// RUN: %clang --target=ia16-pc-msdos -march=i386 -mmemory-model=tiny -ffreestanding -Oz -S %s -o - | FileCheck %s --check-prefix=I386
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=tiny -ffreestanding -O2 -c %s -o %t.o

typedef __UINT32_TYPE__ u32;

// I386-LABEL: parse:
// I386: imull $10,
u32 parse(const char *p) {
  u32 value = 0;
  while (*p >= '0' && *p <= '9')
    value = value * 10u + (u32)(*p++ - '0');
  return value;
}

// I386-LABEL: scale:
// I386: imull $45,
u32 scale(u32 value) { return value * 45u; }
