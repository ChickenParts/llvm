// REQUIRES: vax-registered-target
// RUN: %clang --target=vax-unknown-chickenos -fPIC -O0 -mllvm -verify-machineinstrs -c %s -o %t.o
// RUN: llvm-readobj --relocations %t.o | FileCheck %s --check-prefix=RELOC
// RUN: %clang --target=vax-unknown-chickenos -fPIC -O2 -mllvm -verify-machineinstrs -c %s -o %t.o
// RUN: llvm-readobj --relocations %t.o | FileCheck %s --check-prefix=RELOC
// RUN: %clang --target=vax-unknown-chickenos -fPIC -O2 -S %s -o - | FileCheck %s --check-prefix=ASM

extern _Bool flag;
extern unsigned char byte;
extern unsigned short word;

// RELOC-DAG: R_VAX_GOT32 flag 0x0
// RELOC-DAG: R_VAX_GOT32 byte 0x0
// RELOC-DAG: R_VAX_GOT32 word 0x0

// ASM-LABEL: load_flag:
// ASM: movzbl flag@GOT32,
int load_flag(void) { return flag; }

// ASM-LABEL: load_byte:
// ASM: movzbl byte@GOT32,
int load_byte(void) { return byte; }

// ASM-LABEL: load_word:
// ASM: movzwl word@GOT32,
int load_word(void) { return word; }

// ASM-LABEL: store_byte:
// ASM: movb {{.*}}, byte@GOT32
void store_byte(unsigned char x) { byte = x; }

// ASM-LABEL: store_word:
// ASM: movw {{.*}}, word@GOT32
void store_word(unsigned short x) { word = x; }

void store_constants(void) {
  byte = 37;
  word = 1234;
}

int compare_byte(void) { return byte == 3; }
int branch_flag(void) { return flag ? 37 : 5; }
