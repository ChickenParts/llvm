// REQUIRES: x86-registered-target
// RUN: %clang -target ia16-none-elf -march=8086 -std=gnu23 -Werror -I %S/../../../lib/Headers -O0 -S -emit-llvm %s -o - | FileCheck %s --check-prefix=IR
// RUN: %clang -target ia16-none-elf -march=8086 -std=gnu23 -Werror -I %S/../../../lib/Headers -O2 -S -emit-llvm %s -o - | FileCheck %s --check-prefix=IR
// RUN: %clang -target ia16-none-elf -march=8086 -std=gnu23 -Werror -I %S/../../../lib/Headers -O0 -S %s -o - | FileCheck %s --check-prefix=ASM
// RUN: %clang -target ia16-none-elf -march=8086 -std=gnu23 -Werror -I %S/../../../lib/Headers -O2 -S %s -o - | FileCheck %s --check-prefix=ASM
// RUN: %clang -target ia16-none-elf -march=8086 -std=gnu23 -Werror -I %S/../../../lib/Headers -Oz -S %s -o - | FileCheck %s --check-prefix=ASM

#include <ia16intrin.h>

_Static_assert(sizeof(unsigned short) == 2, "FLAGS helpers are 16-bit");
_Static_assert(sizeof(__ia16_u32) == 4, "EFLAGS helpers are 32-bit");

unsigned short read_flags(void) { return __ia16_read_flags(); }
void write_flags(unsigned short flags) { __ia16_write_flags(flags); }

unsigned short read_flags_twice(void) {
  unsigned short first = __ia16_read_flags();
  unsigned short second = __ia16_read_flags();
  return first ^ second;
}

void write_flags_twice(unsigned short first, unsigned short second) {
  __ia16_write_flags(first);
  __ia16_write_flags(second);
}

__attribute__((target("arch=i386"))) __ia16_u32 read_eflags(void) {
  return __ia16_read_eflags();
}

__attribute__((target("arch=i386"))) void write_eflags(__ia16_u32 flags) {
  __ia16_write_eflags(flags);
}

__attribute__((target("arch=i386"))) void
write_eflags_twice(__ia16_u32 first, __ia16_u32 second) {
  __ia16_write_eflags(first);
  __ia16_write_eflags(second);
}

__attribute__((target("arch=i386"))) __ia16_u32 read_eflags_twice(void) {
  __ia16_u32 first = __ia16_read_eflags();
  __ia16_u32 second = __ia16_read_eflags();
  return first ^ second;
}

unsigned short ordered_memory;

unsigned short read_between_stores(void) {
  ordered_memory = 1;
  unsigned short flags = __ia16_read_flags();
  ordered_memory = 2;
  return flags;
}

void write_between_stores(unsigned short flags) {
  ordered_memory = 1;
  __ia16_write_flags(flags);
  ordered_memory = 2;
}

// IR-LABEL: define{{.*}} i16 @read_flags(
// IR: call{{.*}} i16 asm sideeffect "pushfw\0A\09popw $0"{{.*}}~{cc}{{.*}}~{memory}
// IR-LABEL: define{{.*}} void @write_flags(
// IR: call{{.*}} void asm sideeffect "pushw $0\0A\09popfw"{{.*}}~{cc}{{.*}}~{dirflag}{{.*}}~{memory}
// IR-LABEL: define{{.*}} i32 @read_eflags(
// IR: call{{.*}} void asm sideeffect "pushfl\0A\09popl %eax\0A\09movl %eax, $0"{{.*}}~{cc}{{.*}}~{memory}
// IR-LABEL: define{{.*}} void @write_eflags(
// IR: call{{.*}} void asm sideeffect "movl $0, %eax\0A\09pushl %eax\0A\09popfl"{{.*}}~{cc}{{.*}}~{dirflag}{{.*}}~{memory}
// IR-LABEL: define{{.*}} i16 @read_between_stores(
// IR: store i16 1, ptr @ordered_memory
// IR: call{{.*}} i16 asm sideeffect "pushfw
// IR: store i16 2, ptr @ordered_memory
// IR-LABEL: define{{.*}} void @write_between_stores(
// IR: store i16 1, ptr @ordered_memory
// IR: call{{.*}} void asm sideeffect "pushw
// IR: store i16 2, ptr @ordered_memory

// ASM-LABEL: read_flags:
// ASM: #APP
// ASM-NEXT: pushfw
// ASM-NEXT: popw {{%.*}}
// ASM-NEXT: #NO_APP
// ASM-LABEL: write_flags:
// ASM: #APP
// ASM-NEXT: pushw {{%.*}}
// ASM-NEXT: popfw
// ASM-NEXT: #NO_APP
// ASM-LABEL: read_flags_twice:
// ASM: #APP
// ASM-NEXT: pushfw
// ASM-NEXT: popw {{%.*}}
// ASM-NEXT: #NO_APP
// ASM: #APP
// ASM-NEXT: pushfw
// ASM-NEXT: popw {{%.*}}
// ASM-NEXT: #NO_APP
// ASM-LABEL: write_flags_twice:
// ASM: #APP
// ASM-NEXT: pushw {{%.*}}
// ASM-NEXT: popfw
// ASM-NEXT: #NO_APP
// ASM: #APP
// ASM-NEXT: pushw {{%.*}}
// ASM-NEXT: popfw
// ASM-NEXT: #NO_APP
// ASM-LABEL: read_eflags:
// ASM: #APP
// ASM-NEXT: pushfl
// ASM-NEXT: popl %eax
// ASM-NEXT: movl %eax, {{.*}}
// ASM-NEXT: #NO_APP
// ASM-LABEL: write_eflags:
// ASM: #APP
// ASM-NEXT: movl {{.*}}, %eax
// ASM-NEXT: pushl %eax
// ASM-NEXT: popfl
// ASM-NEXT: #NO_APP
// ASM-LABEL: write_eflags_twice:
// ASM: #APP
// ASM-NEXT: movl {{.*}}, %eax
// ASM-NEXT: pushl %eax
// ASM-NEXT: popfl
// ASM-NEXT: #NO_APP
// ASM: #APP
// ASM-NEXT: movl {{.*}}, %eax
// ASM-NEXT: pushl %eax
// ASM-NEXT: popfl
// ASM-NEXT: #NO_APP
// ASM-LABEL: read_eflags_twice:
// ASM: #APP
// ASM-NEXT: pushfl
// ASM: popl %eax
// ASM-NEXT: movl %eax, {{.*}}
// ASM-NEXT: #NO_APP
// ASM: #APP
// ASM-NEXT: pushfl
// ASM: popl %eax
// ASM-NEXT: movl %eax, {{.*}}
// ASM-NEXT: #NO_APP

