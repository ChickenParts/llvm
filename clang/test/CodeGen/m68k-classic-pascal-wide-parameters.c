// RUN: %clang_cc1 -triple m68k-apple-classic -target-cpu M68000 \
// RUN:   -emit-llvm -o - %s | FileCheck %s

#define pascal __attribute__((m68k_rtd))

typedef signed long long SInt64;
typedef unsigned long long UInt64;

typedef struct WidePair {
  unsigned short high;
  unsigned short low;
} WidePair;

typedef pascal void (*PascalWideParameterProcPtr)(SInt64);
typedef pascal SInt64 (*PascalWideParameterResultProcPtr)(SInt64);
typedef pascal UInt64 (*PascalUnsignedWideParameterProcPtr)(UInt64);
typedef pascal SInt64 (*PascalMixedWideParameterProcPtr)(float, SInt64);
typedef pascal WidePair (*PascalWidePairProcPtr)(SInt64);

// CHECK-LABEL: define{{.*}} m68k_rtdcc void @PascalWideParameterDefinition(i64
pascal void PascalWideParameterDefinition(SInt64 value) {
  (void)value;
}

// CHECK-LABEL: define{{.*}} m68k_rtdcc i64 @PascalWideParameterResultDefinition(i64
pascal SInt64 PascalWideParameterResultDefinition(SInt64 value) {
  return value ^ 0x1122334455667788LL;
}

// CHECK-LABEL: define{{.*}} m68k_rtdcc i64 @PascalUnsignedWideParameterDefinition(i64
pascal UInt64 PascalUnsignedWideParameterDefinition(UInt64 value) {
  return value + 1ULL;
}

// CHECK-LABEL: define{{.*}} m68k_rtdcc void @PascalWidePairDefinition(
// CHECK-SAME: ptr{{.*}}sret(%struct.WidePair){{.*}}align 2
// CHECK-SAME: i64
pascal WidePair PascalWidePairDefinition(SInt64 value) {
  WidePair result = {(unsigned short)(value >> 48), (unsigned short)value};
  return result;
}

// CHECK-LABEL: define{{.*}} m68k_rtdcc i64 @PascalMixedWideParameterDefinition(float
// CHECK-SAME: i64
pascal SInt64 PascalMixedWideParameterDefinition(float real, SInt64 value) {
  union {
    float value;
    unsigned int bits;
  } representation = {real};
  return value ^ representation.bits;
}

// CHECK-LABEL: define{{.*}} void @CallPascalWideParameters(
// CHECK: call m68k_rtdcc void %{{[^ (]+}}(i64
// CHECK: call m68k_rtdcc i64 %{{[^ (]+}}(i64
// CHECK: call m68k_rtdcc i64 %{{[^ (]+}}(i64
void CallPascalWideParameters(PascalWideParameterProcPtr procedure,
                              PascalWideParameterResultProcPtr resultProcedure,
                              PascalUnsignedWideParameterProcPtr unsignedProcedure,
                              SInt64 signedValue, UInt64 unsignedValue) {
  procedure(signedValue);
  volatile SInt64 signedResult = resultProcedure(signedValue);
  volatile UInt64 unsignedResult = unsignedProcedure(unsignedValue);
  (void)signedResult;
  (void)unsignedResult;
}

// CHECK-LABEL: define{{.*}} void @CallPascalWideParametersDirect(
// CHECK: call m68k_rtdcc void @PascalWideParameterDefinition(i64
// CHECK: call m68k_rtdcc i64 @PascalWideParameterResultDefinition(i64
// CHECK: call m68k_rtdcc i64 @PascalUnsignedWideParameterDefinition(i64
void CallPascalWideParametersDirect(SInt64 signedValue, UInt64 unsignedValue) {
  PascalWideParameterDefinition(signedValue);
  volatile SInt64 signedResult =
      PascalWideParameterResultDefinition(signedValue);
  volatile UInt64 unsignedResult =
      PascalUnsignedWideParameterDefinition(unsignedValue);
  (void)signedResult;
  (void)unsignedResult;
}

// CHECK-LABEL: define{{.*}} void @CallPascalMixedWideParameter(
// CHECK: call m68k_rtdcc i64 %{{[^ (]+}}(float{{.*}}, i64
void CallPascalMixedWideParameter(PascalMixedWideParameterProcPtr procedure,
                                  float real, SInt64 value) {
  volatile SInt64 result = procedure(real, value);
  (void)result;
}

// CHECK-LABEL: define{{.*}} void @CallPascalWidePair(
// CHECK: call m68k_rtdcc void %{{[^ (]+}}(
// CHECK-SAME: ptr{{.*}}sret(%struct.WidePair){{.*}}align 2
// CHECK-SAME: i64
// CHECK: call m68k_rtdcc void @PascalWidePairDefinition(
// CHECK-SAME: ptr{{.*}}sret(%struct.WidePair){{.*}}align 2
// CHECK-SAME: i64
void CallPascalWidePair(PascalWidePairProcPtr procedure, SInt64 value) {
  volatile WidePair indirectResult = procedure(value);
  volatile WidePair directResult = PascalWidePairDefinition(value);
  (void)indirectResult;
  (void)directResult;
}
