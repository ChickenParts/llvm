// RUN: %clang_cc1 -triple m68k-apple-classic -target-cpu M68000 \
// RUN:   -ffreestanding -nostdinc \
// RUN:   -isystem %S/../../../llvm/utils/mac68k/include \
// RUN:   -emit-llvm -o - %s | FileCheck %s

#include <MacTypes.h>

typedef pascal void (*PascalProcPtr)(UInt8, SInt16, SInt32, Ptr);

// CHECK-LABEL: define{{.*}} m68k_rtdcc void @PascalDefinition(
pascal void PascalDefinition(UInt8 byte, SInt16 word, SInt32 long_value,
                             Ptr pointer) {
  (void)byte;
  (void)word;
  (void)long_value;
  (void)pointer;
}

// CHECK-LABEL: define{{.*}} void @CallPascal(
// CHECK: call m68k_rtdcc void @PascalDefinition(
void CallPascal(UInt8 byte, SInt16 word, SInt32 long_value, Ptr pointer) {
  PascalDefinition(byte, word, long_value, pointer);
}

// CHECK-LABEL: define{{.*}} void @CallPascalIndirect(
// CHECK: call m68k_rtdcc void %{{.*}}(
void CallPascalIndirect(PascalProcPtr procedure, UInt8 byte, SInt16 word,
                        SInt32 long_value, Ptr pointer) {
  procedure(byte, word, long_value, pointer);
}
