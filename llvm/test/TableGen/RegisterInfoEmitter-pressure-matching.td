// RUN: llvm-tblgen -gen-register-info -I %p/../../include %s | FileCheck %s

include "llvm/Target/Target.td"

def sub0 : SubRegIndex<16, 0>;
def sub1 : SubRegIndex<16, 16>;
foreach I = 0-3 in {
  def A#I : Register<"a"#I> { let Namespace = "Test"; }
}
foreach I = 0-3 in {
  def B#I : Register<"b"#I> { let Namespace = "Test"; }
}
def Pair : RegisterTuples<[sub0, sub1], [(add A0, A1, A2, A3), (add B0, B1, B2, B3)]>;
def Parent : RegisterClass<"Test", [i32], 32, (add Pair)>;
def Child : RegisterClass<"Test", [i16], 16, (add A0, A1)> {
  let GeneratePressureSet = 0;
}
def TestTarget : Target;

// CHECK-LABEL: getNumRegPressureSets() const {
// CHECK-NEXT: return 1;
// CHECK-LABEL: static const char *PressureNameTable[] = {
// CHECK-NEXT: "Parent",
// CHECK-NEXT: };
