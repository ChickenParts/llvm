// REQUIRES: x86-registered-target
// RUN: %clang -target ia16-none-elf -march=8086 -std=gnu23 -I %S/../../../lib/Headers -DTEST_READ -O0 -S -o /dev/null -Xclang -verify=FLOOR %s
// RUN: %clang -target ia16-none-elf -march=8086 -std=gnu23 -I %S/../../../lib/Headers -DTEST_WRITE -O0 -S -o /dev/null -Xclang -verify=FLOOR %s
// RUN: %clang -target ia16-none-elf -march=80286 -std=gnu23 -I %S/../../../lib/Headers -DTEST_READ -O0 -S -o /dev/null -Xclang -verify=FLOOR %s
// RUN: %clang -target ia16-none-elf -march=80286 -std=gnu23 -I %S/../../../lib/Headers -DTEST_WRITE -O0 -S -o /dev/null -Xclang -verify=FLOOR %s
// RUN: %clang -target ia16-none-elf -march=8086 -m80387 -std=gnu23 -I %S/../../../lib/Headers -DTEST_READ -O0 -S -o /dev/null -Xclang -verify=FLOOR %s
// RUN: %clang -target ia16-none-elf -march=8086 -m80387 -std=gnu23 -I %S/../../../lib/Headers -DTEST_WRITE -O0 -S -o /dev/null -Xclang -verify=FLOOR %s
// RUN: %clang -target ia16-none-elf -march=80286 -m80387 -std=gnu23 -I %S/../../../lib/Headers -DTEST_READ -O0 -S -o /dev/null -Xclang -verify=FLOOR %s
// RUN: %clang -target ia16-none-elf -march=80286 -m80387 -std=gnu23 -I %S/../../../lib/Headers -DTEST_WRITE -O0 -S -o /dev/null -Xclang -verify=FLOOR %s
// RUN: %clang -target ia16-none-elf -march=generic -std=gnu23 -I %S/../../../lib/Headers -DTEST_READ -O0 -S -o /dev/null -Xclang -verify=FLOOR %s
// RUN: %clang -target ia16-none-elf -march=80186 -m80387 -std=gnu23 -I %S/../../../lib/Headers -DTEST_READ -O0 -S -o /dev/null -Xclang -verify=FLOOR %s
// RUN: %clang -target ia16-none-elf -march=v20 -m80387 -std=gnu23 -I %S/../../../lib/Headers -DTEST_READ -O0 -S -o /dev/null -Xclang -verify=FLOOR %s
// RUN: %clang -target ia16-none-elf -march=v30 -m80387 -std=gnu23 -I %S/../../../lib/Headers -DTEST_READ -O0 -S -o /dev/null -Xclang -verify=FLOOR %s
// RUN: %clang -target ia16-none-elf -march=8086 -mno-80387 -std=gnu23 -I %S/../../../lib/Headers -DTEST_TARGET -O0 -c -o /dev/null %s
// RUN: %clang -target ia16-none-elf -march=80386 -std=gnu23 -I %S/../../../lib/Headers -DTEST_READ -O0 -c -o /dev/null %s
// RUN: %clang -target ia16-none-elf -march=80486 -std=gnu23 -I %S/../../../lib/Headers -DTEST_WRITE -O0 -c -o /dev/null %s
// RUN: %clang -target ia16-none-elf -march=8086 -m80387 -Xclang -target-feature -Xclang +isa-386 -std=gnu23 -I %S/../../../lib/Headers -DTEST_READ -O0 -c -o /dev/null %s

#include <ia16intrin.h>

unsigned short read_16bit_flags(void) { return __ia16_read_flags(); }
void write_16bit_flags(unsigned short flags) { __ia16_write_flags(flags); }

#if defined(TEST_READ)
__ia16_u32 read_32bit_eflags(void) {
  return __ia16_read_eflags(); // FLOOR-error {{always_inline function '__ia16_read_eflags' requires target feature 'isa-386', but would be inlined into function 'read_32bit_eflags' that is compiled without support for 'isa-386'}}
}
#elif defined(TEST_WRITE)
void write_32bit_eflags(__ia16_u32 flags) {
  __ia16_write_eflags(flags); // FLOOR-error {{always_inline function '__ia16_write_eflags' requires target feature 'isa-386', but would be inlined into function 'write_32bit_eflags' that is compiled without support for 'isa-386'}}
}
#endif

__attribute__((target("arch=i386")))
__ia16_u32 read_32bit_eflags_on_i386(void) {
  return __ia16_read_eflags();
}

__attribute__((target("arch=i386")))
void write_32bit_eflags_on_i386(__ia16_u32 flags) {
  __ia16_write_eflags(flags);
}
