// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -fsso-struct=big-endian -emit-llvm -o - %s | FileCheck %s --check-prefix=BIG
// RUN: %clang_cc1 -triple powerpc64-unknown-linux-gnu -fsso-struct=little-endian -emit-llvm -o - %s | FileCheck %s --check-prefix=LITTLE
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -fsso-struct=native -emit-llvm -o - %s | FileCheck %s --check-prefix=NATIVE
// RUN: not %clang_cc1 -triple x86_64-unknown-linux-gnu -fsso-struct=invalid -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=INVALID

struct DefaultOrder {
  int value;
};

#pragma scalar_storage_order little-endian
struct PragmaLittle {
  int value;
};

#pragma scalar_storage_order default
struct RestoredDefault {
  int value;
};

// BIG-LABEL: define{{.*}} i32 @load_default
// BIG: call i32 @llvm.bswap.i32
// BIG: ret i32
// LITTLE-LABEL: define{{.*}} i32 @load_default
// LITTLE: call i32 @llvm.bswap.i32
// LITTLE: ret i32
// NATIVE-LABEL: define{{.*}} i32 @load_default
// NATIVE-NOT: llvm.bswap
// NATIVE: ret i32
int load_default(struct DefaultOrder *value) { return value->value; }

// An explicit pragma overrides the command-line default.
// BIG-LABEL: define{{.*}} i32 @load_pragma_little
// BIG-NOT: llvm.bswap
// BIG: ret i32
int load_pragma_little(struct PragmaLittle *value) { return value->value; }

// `default` restores -fsso-struct rather than unconditionally selecting native
// order.
// BIG-LABEL: define{{.*}} i32 @load_restored_default
// BIG: call i32 @llvm.bswap.i32
// BIG: ret i32
int load_restored_default(struct RestoredDefault *value) {
  return value->value;
}

// INVALID: error: invalid value 'invalid' in '-fsso-struct=invalid'
