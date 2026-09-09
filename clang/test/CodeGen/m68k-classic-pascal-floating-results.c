// RUN: %clang_cc1 -triple m68k-apple-classic -target-cpu M68000 \
// RUN:   -ffreestanding -nostdsysteminc -nobuiltininc \
// RUN:   -isystem %S/../../../llvm/utils/mac68k/include \
// RUN:   -emit-llvm -o - %s | FileCheck %s

#include <MacTypes.h>

typedef pascal float (*PascalRealProcPtr)(SInt16);
typedef pascal double (*PascalDoubleProcPtr)(SInt16);

// CHECK-LABEL: define{{.*}} m68k_rtdcc{{.*}} float @PascalRealDefinition(
pascal float PascalRealDefinition(SInt16 value) {
  return (float)value;
}

// CHECK-LABEL: define{{.*}} m68k_rtdcc{{.*}} double @PascalDoubleDefinition(
pascal double PascalDoubleDefinition(SInt16 value) {
  return (double)value;
}

// CHECK-LABEL: define{{.*}} m68k_rtdcc{{.*}} double @PascalNoArgDouble(
pascal double PascalNoArgDouble(void) { return 1.0; }

// CHECK-LABEL: define{{.*}} void @CallPascalFloatingDefinitions(
// CHECK: call m68k_rtdcc{{.*}} float @PascalRealDefinition(
// CHECK: call m68k_rtdcc{{.*}} double @PascalDoubleDefinition(
// CHECK: call m68k_rtdcc{{.*}} double @PascalNoArgDouble()
void CallPascalFloatingDefinitions(SInt16 value) {
  volatile float realResult = PascalRealDefinition(value);
  volatile double doubleResult = PascalDoubleDefinition(value);
  volatile double noArgResult = PascalNoArgDouble();
  (void)realResult;
  (void)doubleResult;
  (void)noArgResult;
}

// CHECK-LABEL: define{{.*}} void @CallPascalFloatingResults(
// CHECK: call m68k_rtdcc{{.*}} float %{{[^ (]+}}(
// CHECK: call m68k_rtdcc{{.*}} double %{{[^ (]+}}(
void CallPascalFloatingResults(PascalRealProcPtr realProc,
                               PascalDoubleProcPtr doubleProc,
                               SInt16 value) {
  volatile float realResult = realProc(value);
  volatile double doubleResult = doubleProc(value);
  (void)realResult;
  (void)doubleResult;
}
