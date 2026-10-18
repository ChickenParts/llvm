// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -O0 -emit-llvm -o - %s \
// RUN:   | FileCheck %s --check-prefix=DEFAULT
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu \
// RUN:   -fno-next-argument-evaluation-order -O0 -emit-llvm -o - %s \
// RUN:   | FileCheck %s --check-prefix=DEFAULT
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu \
// RUN:   -fnext-argument-evaluation-order -O0 -emit-llvm -o - %s \
// RUN:   | FileCheck %s --check-prefix=RTL
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu \
// RUN:   -fnext-argument-evaluation-order -O1 -emit-llvm -o - %s \
// RUN:   | FileCheck %s --check-prefix=RTL
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu \
// RUN:   -fnext-argument-evaluation-order -O2 -emit-llvm -o - %s \
// RUN:   | FileCheck %s --check-prefix=RTL

extern int trace(int);
extern int target3(int, int, int);
typedef int (*Target3)(int, int, int);
extern Target3 get_target(void);
extern int target2(int, int);
extern int variadic_target(int, ...);

int direct_call(void) {
  return target3(trace(1), trace(2), trace(3));
}

int indirect_call(void) {
  return get_target()(trace(11), trace(12), trace(13));
}

int nested_call(void) {
  return target2(trace(21), target2(trace(22), trace(23)));
}

int variadic_call(void) {
  return variadic_target(trace(31), trace(32), trace(33));
}

// The option changes expression evaluation order, then restores the source
// parameter order when forming each call.
// RTL-LABEL: define{{.*}} @direct_call(
// RTL: [[D3:%.*]] = {{(tail )?}}call i32 @trace(i32{{.*}} 3)
// RTL-NOT: call i32 @trace(i32{{.*}} 3)
// RTL: [[D2:%.*]] = {{(tail )?}}call i32 @trace(i32{{.*}} 2)
// RTL-NOT: call i32 @trace(i32{{.*}} 2)
// RTL: [[D1:%.*]] = {{(tail )?}}call i32 @trace(i32{{.*}} 1)
// RTL-NOT: call i32 @trace(i32{{.*}} 1)
// RTL: call i32 @target3(i32{{.*}} [[D1]], i32{{.*}} [[D2]], i32{{.*}} [[D3]])

// RTL-LABEL: define{{.*}} @indirect_call(
// RTL: [[F:%.*]] = {{(tail )?}}call ptr @get_target()
// RTL: [[I13:%.*]] = {{(tail )?}}call i32 @trace(i32{{.*}} 13)
// RTL-NOT: call i32 @trace(i32{{.*}} 13)
// RTL: [[I12:%.*]] = {{(tail )?}}call i32 @trace(i32{{.*}} 12)
// RTL-NOT: call i32 @trace(i32{{.*}} 12)
// RTL: [[I11:%.*]] = {{(tail )?}}call i32 @trace(i32{{.*}} 11)
// RTL-NOT: call i32 @trace(i32{{.*}} 11)
// RTL: call i32 [[F]](i32{{.*}} [[I11]], i32{{.*}} [[I12]], i32{{.*}} [[I13]])

// Nested arguments are evaluated recursively in reverse order, while each
// call still receives values in its declared parameter order.
// RTL-LABEL: define{{.*}} @nested_call(
// RTL: [[N23:%.*]] = {{(tail )?}}call i32 @trace(i32{{.*}} 23)
// RTL-NOT: call i32 @trace(i32{{.*}} 23)
// RTL: [[N22:%.*]] = {{(tail )?}}call i32 @trace(i32{{.*}} 22)
// RTL-NOT: call i32 @trace(i32{{.*}} 22)
// RTL: [[INNER:%.*]] = {{(tail )?}}call i32 @target2(i32{{.*}} [[N22]], i32{{.*}} [[N23]])
// RTL: [[N21:%.*]] = {{(tail )?}}call i32 @trace(i32{{.*}} 21)
// RTL-NOT: call i32 @trace(i32{{.*}} 21)
// RTL: call i32 @target2(i32{{.*}} [[N21]], i32{{.*}} [[INNER]])

// The same rule covers variadic tails without changing their ABI positions.
// RTL-LABEL: define{{.*}} @variadic_call(
// RTL: [[V33:%.*]] = {{(tail )?}}call i32 @trace(i32{{.*}} 33)
// RTL-NOT: call i32 @trace(i32{{.*}} 33)
// RTL: [[V32:%.*]] = {{(tail )?}}call i32 @trace(i32{{.*}} 32)
// RTL-NOT: call i32 @trace(i32{{.*}} 32)
// RTL: [[V31:%.*]] = {{(tail )?}}call i32 @trace(i32{{.*}} 31)
// RTL-NOT: call i32 @trace(i32{{.*}} 31)
// RTL: call i32 (i32, ...) @variadic_target(i32{{.*}} [[V31]], i32{{.*}} [[V32]], i32{{.*}} [[V33]])

// The default and explicit disable paths retain the compiler's existing order.
// DEFAULT-LABEL: define{{.*}} @direct_call(
// DEFAULT: [[DD1:%.*]] = call i32 @trace(i32{{.*}} 1)
// DEFAULT: [[DD2:%.*]] = call i32 @trace(i32{{.*}} 2)
// DEFAULT: [[DD3:%.*]] = call i32 @trace(i32{{.*}} 3)
// DEFAULT: call i32 @target3(i32{{.*}} [[DD1]], i32{{.*}} [[DD2]], i32{{.*}} [[DD3]])
