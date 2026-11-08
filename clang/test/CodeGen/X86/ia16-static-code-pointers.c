// REQUIRES: x86-registered-target
// RUN: %clang --target=ia16-pc-msdos -mmemory-model=small -ffreestanding -S -emit-llvm %s -o - | FileCheck %s --check-prefix=IR
// RUN: %clang --target=ia16-pc-msdos -mmemory-model=tiny -ffreestanding -c %s -o %t.tiny.o
// RUN: %clang --target=ia16-pc-msdos -mmemory-model=medium -ffreestanding -c %s -o %t.medium.o
// RUN: %clang --target=ia16-pc-msdos -mmemory-model=compact -ffreestanding -c %s -o %t.compact.o
// RUN: %clang --target=ia16-pc-msdos -mmemory-model=large -ffreestanding -c %s -o %t.large.o
// RUN: %clang --target=ia16-pc-msdos -mmemory-model=small -ffreestanding -c %s -o %t.o
// RUN: llvm-readobj -r %t.o | FileCheck %s --check-prefix=RELOC
// RUN: llvm-objdump -s --section=.data %t.o | FileCheck %s --check-prefix=BYTES

#include <ia16intrin.h>
[[gnu::interrupt]] void isr(ia16_interrupt_frame_ptr_t f) { (void)f; }
void nearfn(void) {}
[[clang::ia16_far, clang::ia16_saveregs, clang::ia16_loadds]] void callback(void) {}
void __far *const vectors[] = {(void __far *)isr, (void __far *)nearfn};
const unsigned long packed = (unsigned long)(void __far *)nearfn;
const unsigned short off = __builtin_ia16_offset((unsigned long)(void __far *)callback);
struct __attribute__((packed)) header {
  unsigned long next;
  unsigned short flags, strategy, interrupt;
};
const struct header device = {0xffffffffUL, 0x8004,
  __builtin_ia16_offset((unsigned long)(void __far *)callback), 0};
int array[10];
const unsigned short data_offset = __builtin_ia16_offset((unsigned long)(void __far *)&array[3]);
const unsigned short literal = __builtin_ia16_offset(0x12345678UL);
// IR: @literal = {{.*}}constant i16 22136
// RELOC: R_386_16 isr
// RELOC: R_386_SUB16 isr!
// RELOC: R_386_SEG16 isr!
// RELOC: R_386_16 nearfn
// RELOC: R_386_SUB16 nearfn!
// RELOC: R_386_SEG16 nearfn!
// RELOC: R_386_16 callback
// RELOC: R_386_16 array
// BYTES: 0010 ffff0480 00000000 06007856
