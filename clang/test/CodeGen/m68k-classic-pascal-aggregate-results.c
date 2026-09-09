// RUN: %clang_cc1 -triple m68k-apple-classic -target-cpu M68000 \
// RUN:   -ffreestanding -nostdsysteminc -nobuiltininc \
// RUN:   -isystem %S/../../../llvm/utils/mac68k/include \
// RUN:   -emit-llvm -o - %s | FileCheck %s

#include <MacTypes.h>

typedef struct BytePair {
  UInt8 first;
  UInt8 second;
} BytePair;

typedef pascal BytePair (*PascalBytePairResultProcPtr)(SInt16);
typedef pascal Point (*PascalPointResultProcPtr)(SInt16);
typedef pascal Rect (*PascalRectResultProcPtr)(SInt16);

// CHECK-LABEL: define{{.*}} m68k_rtdcc void @PascalBytePairResultDefinition(
// CHECK-SAME: ptr{{.*}}sret(%struct.BytePair){{.*}}align 1
pascal BytePair PascalBytePairResultDefinition(SInt16 value) {
  BytePair result = {(UInt8)value, (UInt8)(value + 1)};
  return result;
}

// CHECK-LABEL: define{{.*}} m68k_rtdcc void @PascalPointResultDefinition(
// CHECK-SAME: ptr{{.*}}sret(%struct.Point){{.*}}align 2
pascal Point PascalPointResultDefinition(SInt16 value) {
  Point result = {value, (SInt16)(value + 1)};
  return result;
}

// CHECK-LABEL: define{{.*}} m68k_rtdcc void @PascalRectResultDefinition(
// CHECK-SAME: ptr{{.*}}sret(%struct.Rect){{.*}}align 2
pascal Rect PascalRectResultDefinition(SInt16 value) {
  Rect result = {value, (SInt16)(value + 1), (SInt16)(value + 2),
                 (SInt16)(value + 3)};
  return result;
}

// CHECK-LABEL: define{{.*}} void @CallPascalAggregateResults(
// CHECK: call m68k_rtdcc void %{{[^ (]+}}(
// CHECK-SAME: ptr{{.*}}sret(%struct.BytePair){{.*}}align 1
// CHECK: call m68k_rtdcc void %{{[^ (]+}}(
// CHECK-SAME: ptr{{.*}}sret(%struct.Point){{.*}}align 2
// CHECK: call m68k_rtdcc void %{{[^ (]+}}(
// CHECK-SAME: ptr{{.*}}sret(%struct.Rect){{.*}}align 2
void CallPascalAggregateResults(PascalBytePairResultProcPtr bytePairProc,
                                PascalPointResultProcPtr pointProc,
                                PascalRectResultProcPtr rectProc,
                                SInt16 value) {
  volatile BytePair bytePairResult = bytePairProc(value);
  volatile Point pointResult = pointProc(value);
  volatile Rect rectResult = rectProc(value);
  (void)bytePairResult;
  (void)pointResult;
  (void)rectResult;
}

// CHECK-LABEL: define{{.*}} void @CallPascalAggregateResultsDirect(
// CHECK: call m68k_rtdcc void @PascalBytePairResultDefinition(
// CHECK-SAME: ptr{{.*}}sret(%struct.BytePair){{.*}}align 1
// CHECK: call m68k_rtdcc void @PascalPointResultDefinition(
// CHECK-SAME: ptr{{.*}}sret(%struct.Point){{.*}}align 2
// CHECK: call m68k_rtdcc void @PascalRectResultDefinition(
// CHECK-SAME: ptr{{.*}}sret(%struct.Rect){{.*}}align 2
void CallPascalAggregateResultsDirect(SInt16 value) {
  volatile BytePair bytePairResult = PascalBytePairResultDefinition(value);
  volatile Point pointResult = PascalPointResultDefinition(value);
  volatile Rect rectResult = PascalRectResultDefinition(value);
  (void)bytePairResult;
  (void)pointResult;
  (void)rectResult;
}
