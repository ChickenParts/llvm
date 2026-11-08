// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=compact -fstack-protector-all -O1 -S %s -o - | FileCheck %s --check-prefix=FAR-GUARD
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=tiny -fstack-protector-all -O0 -S %s -o /dev/null
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=tiny -fstack-protector-all -O1 -S %s -o /dev/null
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=tiny -fstack-protector-all -O2 -S %s -o /dev/null
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=tiny -fstack-protector-all -Oz -S %s -o /dev/null
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=small -fstack-protector-all -O0 -S %s -o /dev/null
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=small -fstack-protector-all -O1 -S %s -o /dev/null
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=small -fstack-protector-all -O2 -S %s -o /dev/null
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=small -fstack-protector-all -Oz -S %s -o /dev/null
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=medium -fstack-protector-all -O0 -S %s -o /dev/null
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=medium -fstack-protector-all -O1 -S %s -o /dev/null
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=medium -fstack-protector-all -O2 -S %s -o /dev/null
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=medium -fstack-protector-all -Oz -S %s -o /dev/null
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=compact -fstack-protector-all -O0 -S %s -o /dev/null
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=compact -fstack-protector-all -O1 -S %s -o /dev/null
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=compact -fstack-protector-all -O2 -S %s -o /dev/null
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=compact -fstack-protector-all -Oz -S %s -o /dev/null
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=large -fstack-protector-all -O0 -S %s -o /dev/null
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=large -fstack-protector-all -O1 -S %s -o /dev/null
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=large -fstack-protector-all -O2 -S %s -o /dev/null
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=large -fstack-protector-all -Oz -S %s -o /dev/null

extern void touch(char *);

int protected(int x) {
  char local[16];
  touch(local);
  return x;
}

// FAR-GUARD-LABEL: protected:
// FAR-GUARD: callw touch
// FAR-GUARD: -8(%bp)
// FAR-GUARD: __stack_chk_fail
