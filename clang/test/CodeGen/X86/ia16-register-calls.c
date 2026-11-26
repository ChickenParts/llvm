// REQUIRES: x86-registered-target
// RUN: %clang -target ia16-none-elf -march=8086 -std=gnu23 -O2 -S -emit-llvm %s -o - | FileCheck %s --check-prefix=IR
// RUN: %clang -target ia16-none-elf -march=8086 -std=gnu23 -O0 -c %s -o %t.o
// RUN: %clang -target ia16-none-elf -march=8086 -std=gnu23 -O2 -c %s -o %t.opt.o
// RUN: %clang -target ia16-none-elf -march=8086 -std=gnu23 -O2 -S %s -o - | FileCheck %s --check-prefix=ASM
// RUN: %clang -target ia16-none-elf -march=8086 -std=gnu23 -O2 -S %s -o - | FileCheck %s --check-prefix=ASM386
// RUN: %clang -target ia16-none-omf -march=8086 -std=gnu23 -Oz -c %s -o %t.omf
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=large -std=gnu23 -O2 -c %s -o %t.large.o
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=large -std=gnu23 -O0 -c %s -o %t.large.o0.o
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=large -std=gnu23 -Oz -c %s -o %t.large.oz.o

#include <ia16intrin.h>
_Static_assert(sizeof(__ia16_regs) == 20);

void bios_copy(__ia16_regs *r) { __ia16_intcall(0x15, r); }
void dos_call(__ia16_regs *r) { __ia16_intcall(0x21, r); }
void driver_call(unsigned long address, __ia16_regs *r) {
  __ia16_farcall(address, r);
}
void bios_axbx(unsigned short ax, unsigned short bx) {
  __ia16_intcall_axbx(0x10, ax, bx);
}
__attribute__((target("arch=i386,no-x87")))
void bios_axbx_i386(unsigned short ax, unsigned short bx) {
  __ia16_intcall_axbx(0x10, ax, bx);
}

// IR-LABEL: define{{.*}} void @bios_copy(
// IR: alloca [5 x i16], align 2, addrspace(2)
// IR: call{{.*}}{ i16, i16, i16, i16, i16, i16 } asm sideeffect
// IR-SAME: int $$21
// IR-SAME: "={ax},={bx},={cx},={dx},={di},={si},5,0,2,3,4,~{memory},~{dirflag},~{fpsr},~{flags}"
// IR-LABEL: define{{.*}} void @driver_call(i32
// IR: alloca [12 x i16], align 2, addrspace(2)
// IR: call{{.*}} void asm sideeffect
// IR-SAME: callw 1f
// IR-SAME: lretw
// IR-LABEL: define{{.*}} void @bios_axbx(i16
// IR-NOT: alloca
// IR: call{{.*}}{ i16, i16 } asm sideeffect
// IR-SAME: "={ax},={bx},0,1,~{cx},~{dx},~{si},~{di},~{memory},~{dirflag},~{fpsr},~{flags}"

// ASM-LABEL: bios_copy:
// ASM: #APP
// ASM-NEXT: pushw %bp
// ASM-NEXT: pushw %si
// ASM-NEXT: pushw %ds
// ASM-NEXT: pushw %es
// ASM-NEXT: movw %ss:(%si), %bp
// ASM-NEXT: movw %ss:4(%si), %ds
// ASM-NEXT: movw %ss:6(%si), %es
// ASM-NEXT: movw %ss:8(%si), %bx
// ASM-NEXT: movw %ss:2(%si), %si
// ASM-NEXT: int $21
// ASM: movw %ss:16(%bp), %si
// ASM-NEXT: popw %ax
// ASM-NEXT: popw %ss:(%si)
// ASM-NEXT: popw %ss:4(%si)
// ASM-NEXT: popw %ss:6(%si)
// ASM-NEXT: popw %ss:8(%si)
// ASM-NEXT: movw %ax, %si
// ASM-NEXT: popw %ax
// ASM-NEXT: popw %es
// ASM-NEXT: popw %ds
// ASM: cld
// ASM-NOT: rep movsw
// ASM-LABEL: driver_call:
// ASM: pushw %cs
// ASM-NEXT: callw
// ASM: pushw %ss:22(%si)
// ASM-NEXT: pushw %ss:20(%si)
// ASM: lretw
// ASM: pushfw
// ASM-LABEL: bios_axbx:
// ASM-NOT: subw $20, %sp
// ASM-NOT: pushw %ax
// ASM-NOT: pushw %cx
// ASM-NOT: pushw %dx
// ASM-NOT: pushl
// ASM: #APP
// ASM-NEXT: pushw %bp
// ASM-NEXT: pushw %ds
// ASM-NEXT: pushw %es
// ASM-NEXT: int $16
// ASM-NEXT: cld
// ASM-NEXT: popw %es
// ASM-NEXT: popw %ds
// ASM-NEXT: popw %bp
// ASM-NOT: pushl
// ASM-NOT: popl
// ASM-NOT: rep movsw
// ASM-LABEL: bios_axbx_i386:
// ASM386-LABEL: bios_axbx_i386:
// ASM386: pushl %eax
// ASM386-NEXT: pushl %ebx
// ASM386-NEXT: pushl %ecx
// ASM386-NEXT: pushl %edx
// ASM386-NEXT: pushl %edi
// ASM386-NEXT: pushl %ebp
// ASM386-NEXT: pushl %esi
// ASM386-NEXT: pushw %ds
// ASM386-NEXT: pushw %es
// ASM386-NEXT: int $16
// ASM386: popw %es
// ASM386-NEXT: popw %ds
// ASM386-NEXT: popl %esi
// ASM386-NEXT: popl %ebp
// ASM386-NEXT: popl %edi
// ASM386-NEXT: popl %edx
// ASM386-NEXT: popl %ecx
// ASM386-NEXT: popl %ebx
// ASM386-NEXT: popl %eax

unsigned long packed(void) { return __builtin_ia16_mkfp(0x1234, 0x5678); }
unsigned short segment(void) { return __builtin_ia16_segment(0x12345678UL); }
unsigned short offset(void) { return __builtin_ia16_offset(0x12345678UL); }
// IR-LABEL: define{{.*}} i32 @packed()
// IR: ret i32 305419896
// IR-LABEL: define{{.*}} i16 @segment()
// IR: ret i16 4660
// IR-LABEL: define{{.*}} i16 @offset()
// IR: ret i16 22136
