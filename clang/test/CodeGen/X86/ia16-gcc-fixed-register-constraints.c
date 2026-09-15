// REQUIRES: x86-registered-target
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=small -std=gnu23 \
// RUN:   -ffreestanding -fno-builtin -O0 -S %s -o - | FileCheck %s --check-prefix=ASM
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=small -std=gnu23 \
// RUN:   -ffreestanding -fno-builtin -O0 -S -emit-llvm %s -o - | FileCheck %s --check-prefix=IR
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=small -std=gnu23 \
// RUN:   -ffreestanding -fno-builtin -O2 -mllvm -verify-machineinstrs \
// RUN:   -c %s -o %t.o

// These are the register spellings used by the IA-16 GCC DOS port.  They are
// multi-character constraints, not a sequence of ordinary x86 constraints.
// In particular, Rds must remain DS and Rdl must remain the byte register DL.
void ia16_dos_syscall_probe(unsigned char drive, unsigned short data_segment,
                            unsigned short offset) {
  unsigned short ax, carry;
  __asm__ volatile("int $0x21; sbbw %1, %1"
                   : "=a"(ax), "=r"(carry)
                   : "Rah"((unsigned char)0x47), "Rdl"(drive),
                     "Rds"(data_segment), "S"(offset)
                   : "cc", "memory");
  (void)ax;
  (void)carry;
}

void ia16_dos_byte_registers(unsigned char al, unsigned char ah,
                             unsigned char cl) {
  __asm__ volatile("xorb %0, %0\n\t"
                   "xorb %1, %1\n\t"
                   "xorb %2, %2"
                   : "+Ral"(al), "+Rah"(ah), "+Rcl"(cl)
                   :
                   : "cc");
}

void ia16_dos_segment_clobber(void) {
  __asm__ volatile("int $0x21" ::: "es", "cc");
}

// IR-LABEL: define{{.*}} @ia16_dos_syscall_probe
// IR:       call{{.*}}asm sideeffect
// IR-SAME:  {ah}
// IR-SAME:  {dl}
// IR-SAME:  {ds}
// IR-LABEL: define{{.*}} @ia16_dos_byte_registers
// IR:       call{{.*}}asm sideeffect
// IR-SAME:  {al}
// IR-SAME:  {ah}
// IR-SAME:  {cl}

// ASM-LABEL: ia16_dos_syscall_probe:
// ASM:       movb {{.*}}, %dl
// ASM:       movb $71, %al
// ASM-NEXT:  movb %al, %ah
// ASM:       movw {{.*}}, %ds
// ASM:       int $33
// ASM-LABEL: ia16_dos_byte_registers:
// ASM:       xorb %al, %al
// ASM:       xorb %ah, %ah
// ASM:       xorb %cl, %cl
// ASM-LABEL: ia16_dos_segment_clobber:
// ASM:       int $33
