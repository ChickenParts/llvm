// RUN: %clang_cc1 -triple m68k-next-nextstep -Wno-return-type-c-linkage -emit-llvm -o - %s | FileCheck %s
struct Trivial { int x; };
struct Nontrivial { int x; ~Nontrivial(); };
struct Base { int x; };
struct Derived : Base {};
struct Dynamic { virtual void f(); };
// CHECK-LABEL: define{{.*}} i32 @trivial(
extern "C" Trivial trivial(Trivial x) { return x; }
// CHECK-LABEL: define{{.*}} void @nontrivial(ptr{{.*}}sret
extern "C" Nontrivial nontrivial() { return Nontrivial(); }
// CHECK-LABEL: define{{.*}} void @derived(ptr{{.*}}sret
extern "C" Derived derived() { return Derived(); }
// CHECK-LABEL: define{{.*}} void @dynamic(ptr{{.*}}sret
extern "C" Dynamic dynamic() { return Dynamic(); }
// CHECK-LABEL: define{{.*}} i32 @_Z11cpp_trivial7Trivial(
Trivial cpp_trivial(Trivial x) { return x; }
// CHECK-LABEL: define{{.*}} void @_Z14cpp_nontrivialv(ptr{{.*}}sret
Nontrivial cpp_nontrivial() { return Nontrivial(); }
