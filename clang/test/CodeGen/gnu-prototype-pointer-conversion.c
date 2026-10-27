// RUN: %clang_cc1 -triple m68k-next-nextstep -std=gnu89 -fgnu-prototype-pointer-conversion -emit-llvm -o - -verify %s | FileCheck %s
// RUN: %clang_cc1 -triple m68k-next-nextstep -std=gnu89 -fgnu-prototype-pointer-conversion -ast-dump -verify %s | FileCheck %s --check-prefix=AST
struct header { int size; };
struct message { struct header header; int data; };
void send(struct header *, int); // expected-note {{passing argument to parameter here}}
struct message *next(void);
int side(void);
void test(void) {
  send(next(), side()); // expected-warning {{incompatible pointer types passing}}
}
// CHECK-LABEL: define{{.*}} void @test()
// CHECK: [[MSG:%.*]] = call ptr @next()
// CHECK: [[SIDE:%.*]] = call i32 @side()
// CHECK: call void @send(ptr{{.*}} [[MSG]], i32{{.*}} [[SIDE]])
// CHECK: ret void
// AST: ImplicitCastExpr {{.*}} 'struct header *' <BitCast>
// AST-NEXT: {{.*}}CallExpr {{.*}} 'struct message *'
