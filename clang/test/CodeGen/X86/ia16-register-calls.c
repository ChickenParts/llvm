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
// IR: alloca [10 x i16], align 2, addrspace(2)
// IR: call{{.*}} void asm sideeffect
// IR-SAME: int $$21
// IR-SAME: {si},~{memory},~{dirflag},~{fpsr},~{flags}
// IR-LABEL: define{{.*}} void @driver_call(i32
// IR: alloca [12 x i16], align 2, addrspace(2)
// IR: call{{.*}} void asm sideeffect
// IR-SAME: callw 1f
// IR-SAME: lretw
// IR-LABEL: define{{.*}} void @bios_axbx(i16
// IR-NOT: alloca
// IR: call{{.*}}void asm sideeffect
// IR-SAME: int $$16
// IR-SAME: "{ax},{bx},~{memory},~{dirflag},~{fpsr},~{flags}"

// ASM-LABEL: bios_copy:
// ASM: pushw %bp
// ASM: pushw %ds
// ASM-NEXT: pushw %es
// ASM-NEXT: pushw %si
// ASM: movw %ss:14(%si), %ds
// ASM-NEXT: movw %ss:16(%si), %es
// ASM-NEXT: movw %ss:8(%si), %si
// ASM-NEXT: int $21
// ASM-NEXT: pushfw
// ASM: movw %ss:20(%bp), %si
// ASM-NEXT: cld
// ASM-NEXT: movw %si, %di
// ASM-NEXT: movw %bp, %si
// ASM-NEXT: pushw %ss
// ASM-NEXT: popw %ds
// ASM-NEXT: pushw %ss
// ASM-NEXT: popw %es
// ASM-NEXT: movw $10, %cx
// ASM-NEXT: rep movsw
// ASM-NEXT: addw $20, %sp
// ASM-NEXT: popw %si
// ASM-NEXT: popw %es
// ASM-NEXT: popw %ds
// ASM-NEXT: popw %bp
// ASM-LABEL: driver_call:
// ASM: pushw %cs
// ASM-NEXT: callw
// ASM: pushw %ss:22(%si)
// ASM-NEXT: pushw %ss:20(%si)
// ASM: lretw
// ASM: pushfw
// ASM-LABEL: bios_axbx:
// ASM-NOT: subw $20, %sp
// ASM-NOT: pushl
// ASM: int $16
// ASM: cld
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
