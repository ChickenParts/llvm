// RUN: llvm-tblgen -gen-register-info -I %p/../../include %s | FileCheck %s

include "llvm/Target/Target.td"
foreach I = 0-20 in {
  def R#I : Register<"r"#I> { let Namespace = "Test"; }
}
def Disabled : RegisterClass<"Test", [i32], 32, (add R0, R1, R2, R3, R4)> { let GeneratePressureSet = 0; }
def EnabledB : RegisterClass<"Test", [i32], 32, (add R0, R5, R6, R7, R8, R9, R10, R11, R12)>;
def EnabledC : RegisterClass<"Test", [i32], 32, (add R0, R13, R14, R15, R16, R17, R18, R19, R20)>;
def TestTarget : Target;

// CHECK-LABEL: getNumRegPressureSets() const {
// CHECK-NEXT: return 4;
// CHECK-LABEL: static const char *PressureNameTable[] = {
// CHECK-NEXT: "Disabled_and_EnabledB",
// CHECK-NEXT: "EnabledB",
// CHECK-NEXT: "EnabledC",
// CHECK-NEXT: "EnabledB_with_EnabledC",
// CHECK-NEXT: };
