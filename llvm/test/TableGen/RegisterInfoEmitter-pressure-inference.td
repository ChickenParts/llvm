// RUN: llvm-tblgen -gen-register-info -I %p/../../include %s | FileCheck %s
// RUN: llvm-tblgen -gen-register-info -I %p/../../include -DWITH_DISABLED %s | FileCheck %s

// A class that opts out of pressure generation must not introduce pressure
// dimensions through its intersections with ordinary allocatable classes.
include "llvm/Target/Target.td"
foreach I = 0-11 in {
  def R#I : Register<"r"#I> { let Namespace = "Test"; }
}
def All : RegisterClass<"Test", [i32], 32,
                        (add R0, R1, R2, R3, R4, R5, R6, R7, R8, R9, R10, R11)>;
def Left : RegisterClass<"Test", [i32], 32,
                         (add R0, R1, R2, R3, R4, R5, R6, R7)>;
#ifdef WITH_DISABLED
// A smaller-spill alias also must not replace the pressure representative.
def AAlias : RegisterClass<"Test", [i16], 16,
                           (add R0, R1, R2, R3, R4, R5, R6, R7)> {
  let GeneratePressureSet = 0;
}
def AAARight : RegisterClass<"Test", [i32], 32,
                          (add R4, R5, R6, R7, R8, R9, R10, R11)> {
  let GeneratePressureSet = 0;
}
#endif
def TestTarget : Target;

// CHECK-LABEL: getNumRegPressureSets() const {
// CHECK-NEXT: return 2;
// CHECK-LABEL: static const char *PressureNameTable[] = {
// CHECK-NEXT: "Left",
// CHECK-NEXT: "All",
// CHECK-NEXT: };

// CHECK-LABEL: PSetRegClassTable[] = {
// CHECK-NEXT: Test::LeftRegClassID,
// CHECK-NEXT: Test::AllRegClassID,
// CHECK-NEXT: };
