// RUN: %clang_cc1 -triple m68k-apple-classic -target-cpu M68000 \
// RUN:   -ffreestanding -nostdsysteminc -nobuiltininc \
// RUN:   -isystem %S/../../../llvm/utils/mac68k/include \
// RUN:   -emit-llvm -o - %s | FileCheck %s

#include <MacTypes.h>

typedef pascal void (*PascalFloatingParameterProcPtr)(float, double, SInt16);
typedef pascal double (*PascalFloatingRoundTripProcPtr)(double);
typedef pascal Point (*PascalPointFromRealProcPtr)(float);

// CHECK-LABEL: define{{.*}} m68k_rtdcc void @PascalFloatingParameterDefinition(
// CHECK-SAME: float{{.*}}, double{{.*}}, i16
pascal void PascalFloatingParameterDefinition(float realValue,
                                               double doubleValue,
                                               SInt16 tag) {
  volatile float realSink = realValue;
  volatile double doubleSink = doubleValue;
  volatile SInt16 tagSink = tag;
  (void)realSink;
  (void)doubleSink;
  (void)tagSink;
}

// CHECK-LABEL: define{{.*}} m68k_rtdcc{{.*}} double @PascalFloatingRoundTrip(
// CHECK-SAME: double
pascal double PascalFloatingRoundTrip(double value) { return value; }

// CHECK-LABEL: define{{.*}} m68k_rtdcc void @PascalPointFromReal(
// CHECK-SAME: ptr{{.*}}sret(%struct.Point){{.*}}align 2{{.*}}, float
pascal Point PascalPointFromReal(float value) {
  Point result = {(SInt16)value, (SInt16)(value + 1.0f)};
  return result;
}

// CHECK-LABEL: define{{.*}} void @CallPascalFloatingParameters(
// CHECK: call m68k_rtdcc void @PascalFloatingParameterDefinition(
// CHECK-SAME: float{{.*}}, double{{.*}}, i16
// CHECK: call m68k_rtdcc void %{{[^ (]+}}(
// CHECK-SAME: float{{.*}}, double{{.*}}, i16
// CHECK: call m68k_rtdcc{{.*}} double %{{[^ (]+}}(double
// CHECK: call m68k_rtdcc void @PascalPointFromReal(
// CHECK-SAME: ptr{{.*}}sret(%struct.Point){{.*}}align 2{{.*}}, float
// CHECK: call m68k_rtdcc void %{{[^ (]+}}(
// CHECK-SAME: ptr{{.*}}sret(%struct.Point){{.*}}align 2{{.*}}, float
void CallPascalFloatingParameters(PascalFloatingParameterProcPtr procedure,
                                  PascalFloatingRoundTripProcPtr roundTrip,
                                  PascalPointFromRealProcPtr pointFromReal,
                                  float realValue, double doubleValue,
                                  SInt16 tag) {
  PascalFloatingParameterDefinition(realValue, doubleValue, tag);
  procedure(realValue, doubleValue, tag);
  volatile double result = roundTrip(doubleValue);
  volatile Point directPoint = PascalPointFromReal(realValue);
  volatile Point indirectPoint = pointFromReal(realValue);
  (void)result;
  (void)directPoint;
  (void)indirectPoint;
}
