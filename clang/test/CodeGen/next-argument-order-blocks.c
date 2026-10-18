// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -fblocks -O0 -emit-llvm -o - %s | FileCheck %s --check-prefix=DEFAULT
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -fblocks -fno-next-argument-evaluation-order -O0 -emit-llvm -o - %s | FileCheck %s --check-prefix=DEFAULT
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -fblocks -fnext-argument-evaluation-order -O0 -emit-llvm -o - %s | FileCheck %s --check-prefix=RTL
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -fblocks -fnext-argument-evaluation-order -O1 -emit-llvm -o - %s | FileCheck %s --check-prefix=RTL
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -fblocks -fnext-argument-evaluation-order -O2 -emit-llvm -o - %s | FileCheck %s --check-prefix=RTL

typedef int (^Block3)(int, int, int);
extern int trace(int);
extern Block3 get_block(void);

int block_parameter_call(Block3 B) {
  return B(trace(1), trace(2), trace(3));
}

int block_return_call(void) {
  return get_block()(trace(11), trace(12), trace(13));
}

// The hidden block pointer remains the first ABI argument; explicit arguments
// are evaluated in reverse, then passed in their declared parameter order.
// RTL-LABEL: define{{.*}} @block_parameter_call(
// RTL: [[P3:%.*]] = {{(tail )?}}call i32 @trace(i32{{.*}} 3)
// RTL-NOT: call i32 @trace(i32{{.*}} 3)
// RTL: [[P2:%.*]] = {{(tail )?}}call i32 @trace(i32{{.*}} 2)
// RTL-NOT: call i32 @trace(i32{{.*}} 2)
// RTL: [[P1:%.*]] = {{(tail )?}}call i32 @trace(i32{{.*}} 1)
// RTL-NOT: call i32 @trace(i32{{.*}} 1)
// RTL: call{{.*}}i32 {{.*}}(ptr{{.*}}, i32{{.*}} [[P1]], i32{{.*}} [[P2]], i32{{.*}} [[P3]])

// The block-valued callee is evaluated before the explicit call arguments.
// RTL-LABEL: define{{.*}} @block_return_call(
// RTL: [[BLOCK:%.*]] = {{(tail )?}}call ptr @get_block()
// RTL: [[R13:%.*]] = {{(tail )?}}call i32 @trace(i32{{.*}} 13)
// RTL-NOT: call i32 @trace(i32{{.*}} 13)
// RTL: [[R12:%.*]] = {{(tail )?}}call i32 @trace(i32{{.*}} 12)
// RTL-NOT: call i32 @trace(i32{{.*}} 12)
// RTL: [[R11:%.*]] = {{(tail )?}}call i32 @trace(i32{{.*}} 11)
// RTL-NOT: call i32 @trace(i32{{.*}} 11)
// RTL: call{{.*}}i32 {{.*}}(ptr{{.*}} [[BLOCK]], i32{{.*}} [[R11]], i32{{.*}} [[R12]], i32{{.*}} [[R13]])

// DEFAULT-LABEL: define{{.*}} @block_parameter_call(
// DEFAULT: [[D1:%.*]] = call i32 @trace(i32{{.*}} 1)
// DEFAULT: [[D2:%.*]] = call i32 @trace(i32{{.*}} 2)
// DEFAULT: [[D3:%.*]] = call i32 @trace(i32{{.*}} 3)
// DEFAULT: call{{.*}}i32 {{.*}}(ptr{{.*}}, i32{{.*}} [[D1]], i32{{.*}} [[D2]], i32{{.*}} [[D3]])
// DEFAULT-LABEL: define{{.*}} @block_return_call(
// DEFAULT: [[DRBLOCK:%.*]] = call ptr @get_block()
// DEFAULT: [[DR1:%.*]] = call i32 @trace(i32{{.*}} 11)
// DEFAULT: [[DR2:%.*]] = call i32 @trace(i32{{.*}} 12)
// DEFAULT: [[DR3:%.*]] = call i32 @trace(i32{{.*}} 13)
// DEFAULT: call{{.*}}i32 {{.*}}(ptr{{.*}} [[DRBLOCK]], i32{{.*}} [[DR1]], i32{{.*}} [[DR2]], i32{{.*}} [[DR3]])
