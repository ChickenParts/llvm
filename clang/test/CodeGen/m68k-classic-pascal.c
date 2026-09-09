// RUN: %clang_cc1 -triple m68k-apple-classic -target-cpu M68000 \
// RUN:   -ffreestanding -nostdsysteminc -nobuiltininc \
// RUN:   -isystem %S/../../../llvm/utils/mac68k/include \
// RUN:   -emit-llvm -o - %s | FileCheck %s

#include <MacTypes.h>

typedef pascal void (*PascalProcPtr)(UInt8, SInt16, SInt32, Ptr);
typedef pascal void (*PascalPointProcPtr)(Point);
typedef pascal void (*PascalPointRectProcPtr)(Point, Rect);
typedef pascal Boolean (*PascalBooleanProcPtr)(SInt16);
typedef pascal SInt16 (*PascalWordProcPtr)(SInt16);
typedef pascal SInt32 (*PascalLongProcPtr)(SInt16);
typedef pascal long long (*PascalQuadProcPtr)(SInt16);
typedef pascal Ptr (*PascalPointerProcPtr)(SInt16);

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
// CHECK: call m68k_rtdcc void %{{[^ (]+}}(
void CallPascalIndirect(PascalProcPtr procedure, UInt8 byte, SInt16 word,
                        SInt32 long_value, Ptr pointer) {
  procedure(byte, word, long_value, pointer);
}

// CHECK-LABEL: define{{.*}} m68k_rtdcc void @PascalPointDefinition(
// CHECK-SAME: ptr{{[^,]*}}byval(%struct.Point){{[^,]*}}align 2
pascal void PascalPointDefinition(Point point) {
  volatile SInt16 coordinate = (SInt16)(point.v + point.h);
  (void)coordinate;
}

// CHECK-LABEL: define{{.*}} m68k_rtdcc void @PascalPointRectDefinition(
// CHECK-SAME: ptr{{[^,]*}}byval(%struct.Point){{[^,]*}}align 2
// CHECK-SAME: ptr{{[^,]*}}byval(%struct.Rect){{[^,]*}}align 2
pascal void PascalPointRectDefinition(Point point, Rect rect) {
  volatile SInt16 coordinate =
      (SInt16)(point.v + point.h + rect.top + rect.right);
  (void)coordinate;
}

// CHECK-LABEL: define{{.*}} void @CallPascalPoint(
// CHECK: call m68k_rtdcc void %{{[^ (]+}}(
// CHECK-SAME: ptr{{[^,]*}}byval(%struct.Point){{[^,]*}}align 2
void CallPascalPoint(PascalPointProcPtr procedure, Point point) {
  procedure(point);
}

// CHECK-LABEL: define{{.*}} void @CallPascalPointRect(
// CHECK: call m68k_rtdcc void %{{[^ (]+}}(
// CHECK-SAME: ptr{{[^,]*}}byval(%struct.Point){{[^,]*}}align 2
// CHECK-SAME: ptr{{[^,]*}}byval(%struct.Rect){{[^,]*}}align 2
void CallPascalPointRect(PascalPointRectProcPtr procedure, Point point,
                         Rect rect) {
  procedure(point, rect);
}
// CHECK-LABEL: define{{.*}} m68k_rtdcc{{.*}} i8 @PascalBooleanDefinition(
pascal Boolean PascalBooleanDefinition(SInt16 value) {
  return (Boolean)(value != 0);
}

// CHECK-LABEL: define{{.*}} m68k_rtdcc{{.*}} i16 @PascalWordDefinition(
pascal SInt16 PascalWordDefinition(SInt16 value) { return value; }

// CHECK-LABEL: define{{.*}} m68k_rtdcc{{.*}} i32 @PascalLongDefinition(
pascal SInt32 PascalLongDefinition(SInt16 value) { return value; }

// CHECK-LABEL: define{{.*}} m68k_rtdcc{{.*}} i64 @PascalQuadDefinition(
pascal long long PascalQuadDefinition(SInt16 value) {
  return ((long long)value << 32) | (UInt16)value;
}

// CHECK-LABEL: define{{.*}} m68k_rtdcc{{.*}} ptr @PascalPointerDefinition(
pascal Ptr PascalPointerDefinition(SInt16 value) {
  return (Ptr)(uintptr_t)(UInt16)value;
}

// CHECK-LABEL: define{{.*}} void @CallPascalScalarResults(
// CHECK: call m68k_rtdcc{{.*}} i8 %{{[^ (]+}}(
// CHECK: call m68k_rtdcc{{.*}} i16 %{{[^ (]+}}(
// CHECK: call m68k_rtdcc{{.*}} i32 %{{[^ (]+}}(
// CHECK: call m68k_rtdcc{{.*}} ptr %{{[^ (]+}}(
void CallPascalScalarResults(PascalBooleanProcPtr booleanProc,
                             PascalWordProcPtr wordProc,
                             PascalLongProcPtr longProc,
                             PascalPointerProcPtr pointerProc,
                             SInt16 value) {
  volatile Boolean booleanResult = booleanProc(value);
  volatile SInt16 wordResult = wordProc(value);
  volatile SInt32 longResult = longProc(value);
  volatile Ptr pointerResult = pointerProc(value);
  (void)booleanResult;
  (void)wordResult;
  (void)longResult;
  (void)pointerResult;
}

// CHECK-LABEL: define{{.*}} void @CallPascalQuadResults(
// CHECK: call m68k_rtdcc{{.*}} i64 @PascalQuadDefinition(
// CHECK: call m68k_rtdcc{{.*}} i64 %{{[^ (]+}}(
void CallPascalQuadResults(PascalQuadProcPtr quadProc, SInt16 value) {
  volatile long long directResult = PascalQuadDefinition(value);
  volatile long long indirectResult = quadProc(value);
  (void)directResult;
  (void)indirectResult;
}
