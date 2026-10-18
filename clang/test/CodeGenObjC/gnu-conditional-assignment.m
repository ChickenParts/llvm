// RUN: %clang_cc1 -x objective-c -std=gnu11 -fgnu-conditional-lvalues -emit-llvm -o - %s | FileCheck %s

struct OneBit {
  unsigned long selected : 1;
};

struct TwoBits {
  unsigned long selected : 2;
};

void objc_conditional_store(int Choose, struct OneBit *One,
                            struct TwoBits *Two, unsigned long Value) {
  (Choose ? One->selected : Two->selected) = Value;
}

// CHECK-LABEL: define{{.*}} @objc_conditional_store(
// CHECK: br i1
// CHECK: store i{{[0-9]+}}
// CHECK: store i{{[0-9]+}}
