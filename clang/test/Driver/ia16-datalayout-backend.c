// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=tiny -O0 -c %s -o /dev/null
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=small -O0 -c %s -o /dev/null
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=medium -O0 -c %s -o /dev/null
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=compact -O0 -c %s -o /dev/null
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=large -O0 -c %s -o /dev/null
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=tiny -O2 -c %s -o /dev/null
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=small -O2 -c %s -o /dev/null
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=medium -O2 -c %s -o /dev/null
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=compact -O2 -c %s -o /dev/null
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=large -O2 -c %s -o /dev/null
// RUN: %clang -target ia16-pc-dos -march=8086 -mmemory-model=tiny -O0 -c %s -o %t-tiny.obj
// RUN: %clang -target ia16-pc-dos -march=8086 -mmemory-model=small -O0 -c %s -o %t-small.obj
// RUN: %clang -target ia16-pc-dos -march=8086 -mmemory-model=medium -O0 -c %s -o %t-medium.obj
// RUN: %clang -target ia16-pc-dos -march=8086 -mmemory-model=compact -O0 -c %s -o %t-compact.obj
// RUN: %clang -target ia16-pc-dos -march=8086 -mmemory-model=large -O0 -c %s -o %t-large.obj

// This is deliberately a driver-to-object test rather than another cc1 IR
// spelling check. It catches disagreement between Clang's TargetInfo layout and
// Triple::computeDataLayout, and it exercises real near-stack FrameIndex
// lowering when default data pointers are far in compact/large models.

volatile unsigned short sink;

unsigned short f(unsigned short a, unsigned short b) {
  unsigned short local[5];
  local[0] = a;
  local[4] = b;
  sink = local[a & 3];
  return (unsigned short)(a + b + local[4]);
}
