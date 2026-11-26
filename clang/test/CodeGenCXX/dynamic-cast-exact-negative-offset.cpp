// RUN: %clang_cc1 -triple i386-unknown-linux-gnu -O1 -disable-llvm-passes \
// RUN:   -emit-llvm -std=c++11 -o - %s | FileCheck %s --check-prefix=CHECK32
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -O1 -disable-llvm-passes \
// RUN:   -emit-llvm -std=c++11 -o - %s | FileCheck %s --check-prefix=CHECK64

struct Primary {
  virtual ~Primary();
};

struct Secondary {
  virtual ~Secondary();
};

struct Derived final : Primary, Secondary {};

// CHECK32-LABEL: define {{.*}}@_Z{{[0-9]+}}castFromSecondaryP9Secondary(
// CHECK32: getelementptr inbounds i8, ptr {{.*}}, i32 -4
// CHECK64-LABEL: define {{.*}}@_Z{{[0-9]+}}castFromSecondaryP9Secondary(
// CHECK64: getelementptr inbounds i8, ptr {{.*}}, i64 -8
Derived *castFromSecondary(Secondary *src) {
  return dynamic_cast<Derived *>(src);
}
