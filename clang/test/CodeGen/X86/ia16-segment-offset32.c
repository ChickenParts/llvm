// REQUIRES: x86-registered-target
// RUN: %clang --target=ia16-pc-msdos -march=8086 -std=gnu23 -O2 -S -mllvm -verify-machineinstrs %s -o - | FileCheck %s
// RUN: %clang --target=ia16-pc-msdos -march=8086 -std=gnu23 -DBAD -fsyntax-only -Xclang -verify %s

#define I386 [[gnu::target("arch=i386")]]

#ifndef BAD
// CHECK-LABEL: selectors:
// CHECK: movw {{%[a-z]+}}, %fs
// CHECK: movw {{%[a-z]+}}, %gs
// CHECK: movw %fs, {{%[a-z]+}}
// CHECK: movw %gs, {{%[a-z]+}}
I386 unsigned selectors(unsigned fs, unsigned gs) {
  __builtin_ia16_write_fs(fs);
  __builtin_ia16_write_gs(gs);
  unsigned f = __builtin_ia16_read_fs();
  return f + __builtin_ia16_read_gs();
}

// CHECK-LABEL: accesses:
// CHECK: movb %ds:(%eax), %dl
// CHECK: movw %es:(%eax), %dx
// CHECK: movl %fs:(%eax), %edx
// CHECK: movb %dl, %gs:(%eax)
// CHECK: movw %dx, %ss:(%eax)
// CHECK: movl %edx, %ds:(%eax)
I386 void accesses(unsigned long off) {
  unsigned char b = __builtin_ia16_seg_load8(0, off);
  unsigned short w = __builtin_ia16_seg_load16(1, off + 1);
  unsigned long l = __builtin_ia16_seg_load32(2, off + 3);
  __builtin_ia16_seg_store8(3, off, b);
  __builtin_ia16_seg_store16(4, off + 1, w);
  __builtin_ia16_seg_store32(0, off + 3, l);
}
#else
unsigned no_386(void) {
  return __builtin_ia16_read_fs(); // expected-error {{80386 or later}}
}

I386 void bad_segment(unsigned seg) {
  __builtin_ia16_seg_store32(seg, 0x10000, 0); // expected-error {{constant integer}}
  (void)__builtin_ia16_seg_load8(5, 0x10000); // expected-error {{outside the valid range}}
}
#endif
