// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple i386-unknown-none-elf -target-cpu i386 -std=c23 -ffreestanding -I %S/../../../lib/Headers -O2 -emit-llvm -o - %s | FileCheck %s --check-prefix=IR
// RUN: %clang_cc1 -triple i386-unknown-none-elf -target-cpu i386 -std=c23 -ffreestanding -I %S/../../../lib/Headers -O0 -S -o - %s | FileCheck %s --check-prefixes=ASM,STORE
// RUN: %clang_cc1 -triple i386-unknown-none-elf -target-cpu i386 -std=c23 -ffreestanding -I %S/../../../lib/Headers -O2 -S -o - %s | FileCheck %s --check-prefixes=ASM,STORE
// RUN: %clang_cc1 -triple i386-unknown-none-elf -target-cpu i386 -std=c23 -ffreestanding -I %S/../../../lib/Headers -Oz -S -o - %s | FileCheck %s --check-prefixes=ASM,STORE
// RUN: %clang_cc1 -triple i386-pc-msdos -target-cpu i386 -std=c23 -ffreestanding -I %S/../../../lib/Headers -O2 -S -o - %s | FileCheck %s --check-prefixes=ASM,STORE
// RUN: %clang -target i386-pc-msdos -march=i386 -std=c23 -O2 -S -o - %s | FileCheck %s --check-prefix=ASM

#include <x86systemintrin.h>

unsigned short read_ds(void) { return __builtin_x86_read_ds(); }
unsigned short read_es(void) { return __builtin_x86_read_es(); }
unsigned short read_ss(void) { return __builtin_x86_read_ss(); }

unsigned short header_read_ds(void) { return x86_read_ds(); }
unsigned short header_read_es(void) { return x86_read_es(); }
unsigned short header_read_ss(void) { return x86_read_ss(); }

unsigned short read_ss_twice(void) {
  return __builtin_x86_read_ss() ^ __builtin_x86_read_ss();
}

void discard_es(void) { (void)__builtin_x86_read_es(); }

void store_then_read_ss(unsigned *address) {
  *address = 1;
  (void)__builtin_x86_read_ss();
}

#if !__STDC_HOSTED__
void store_es8(unsigned short selector, unsigned offset, unsigned char value) {
  x86_store_es8(selector, offset, value);
}

void store_es16(unsigned short selector, unsigned offset, unsigned short value) {
  x86_store_es16(selector, offset, value);
}

void store_es32(unsigned short selector, unsigned offset, unsigned value) {
  x86_store_es32(selector, offset, value);
}

void store_es_between(unsigned *address, unsigned short selector,
                      unsigned offset, unsigned char value) {
  address[0] = 1;
  x86_store_es8(selector, offset, value);
  address[1] = 2;
}
#endif

// Selector reads observe live machine state and remain ordered even when the
// result is unused. Repeated reads must not be common-subexpression folded.
// IR-LABEL: define{{.*}} i16 @read_ds()
// IR: call i16 @llvm.x86.read.ds()
// IR-LABEL: define{{.*}} i16 @read_es()
// IR: call i16 @llvm.x86.read.es()
// IR-LABEL: define{{.*}} i16 @read_ss()
// IR: call i16 @llvm.x86.read.ss()
// IR-LABEL: define{{.*}} i16 @header_read_ds()
// IR: call i16 @llvm.x86.read.ds()
// IR-LABEL: define{{.*}} i16 @header_read_es()
// IR: call i16 @llvm.x86.read.es()
// IR-LABEL: define{{.*}} i16 @header_read_ss()
// IR: call i16 @llvm.x86.read.ss()
// IR-LABEL: define{{.*}} i16 @read_ss_twice()
// IR-COUNT-2: call i16 @llvm.x86.read.ss()
// IR-LABEL: define{{.*}} void @discard_es()
// IR: call i16 @llvm.x86.read.es()
// IR-LABEL: define{{.*}} void @store_then_read_ss(ptr
// IR: store i32 1, ptr
// IR: call i16 @llvm.x86.read.ss()
// IR-LABEL: define{{.*}} void @store_es8(
// IR: call i16 @llvm.x86.store.es8(i16
// IR-LABEL: define{{.*}} void @store_es16(
// IR: call i16 @llvm.x86.store.es16(i16
// IR-LABEL: define{{.*}} void @store_es32(
// IR: call i16 @llvm.x86.store.es32(i16
// IR-LABEL: define{{.*}} void @store_es_between(
// IR: store i32 1, ptr
// IR: call i16 @llvm.x86.store.es8(i16
// IR: store i32 2, ptr

// The 386 implementation reads each visible selector with MOV r16, Sreg.
// ASM-LABEL: read_ds:
// ASM: movw %ds, %ax
// ASM-LABEL: read_es:
// ASM: movw %es, %ax
// ASM-LABEL: read_ss:
// ASM: movw %ss, %ax
// ASM-LABEL: header_read_ds:
// ASM: movw %ds, %ax
// ASM-LABEL: header_read_es:
// ASM: movw %es, %ax
// ASM-LABEL: header_read_ss:
// ASM: movw %ss, %ax
// ASM-LABEL: read_ss_twice:
// ASM: movw %ss,
// ASM: movw %ss,
// ASM-LABEL: discard_es:
// ASM: movw %es, %ax
// ASM-LABEL: store_then_read_ss:
// ASM: movl $1,
// ASM: movw %ss,
// STORE-LABEL: store_es8:
// STORE: movw %es, [[OLD8:%[a-z]+]]
// STORE-NEXT: movw {{%[a-z]+}}, %es
// STORE-NEXT: movb {{%[a-z]+}}, %es:({{%[a-z]+}})
// STORE-NEXT: movw [[OLD8]], %es
// STORE-LABEL: store_es16:
// STORE: movw %es, [[OLD16:%[a-z]+]]
// STORE-NEXT: movw {{%[a-z]+}}, %es
// STORE-NEXT: movw {{%[a-z]+}}, %es:({{%[a-z]+}})
// STORE-NEXT: movw [[OLD16]], %es
// STORE-LABEL: store_es32:
// STORE: movw %es, [[OLD32:%[a-z]+]]
// STORE-NEXT: movw {{%[a-z]+}}, %es
// STORE-NEXT: movl {{%[a-z]+}}, %es:({{%[a-z]+}})
// STORE-NEXT: movw [[OLD32]], %es
// STORE-LABEL: store_es_between:
// STORE: movw %es, [[OLD_BETWEEN:%[a-z]+]]
// STORE-NEXT: movw {{%[a-z]+}}, %es
// STORE-NEXT: movb {{%[a-z]+}}, %es:({{%[a-z]+}})
// STORE-NEXT: movw [[OLD_BETWEEN]], %es
