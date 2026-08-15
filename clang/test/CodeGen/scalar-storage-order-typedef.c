// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -emit-llvm -o - %s | FileCheck %s --check-prefixes=COMMON,LE
// RUN: %clang_cc1 -triple powerpc64-unknown-linux-gnu -emit-llvm -o - %s | FileCheck %s --check-prefixes=COMMON,BE

struct Shared {
  int value;
};

typedef struct Shared
    __attribute__((scalar_storage_order("big-endian"))) BigShared;
typedef struct Shared
    __attribute__((scalar_storage_order("little-endian"))) LittleShared;

// COMMON-LABEL: define{{.*}} i32 @load_big
// LE: call i32 @llvm.bswap.i32
// BE-NOT: llvm.bswap
// COMMON: ret i32
int load_big(BigShared *value) { return value->value; }

// COMMON-LABEL: define{{.*}} i32 @load_little
// LE-NOT: llvm.bswap
// BE: call i32 @llvm.bswap.i32
// COMMON: ret i32
int load_little(LittleShared *value) { return value->value; }

// COMMON-LABEL: define{{.*}} void @store_big
// LE: call i32 @llvm.bswap.i32
// BE-NOT: llvm.bswap
// COMMON: store i32
void store_big(BigShared *value, int x) { value->value = x; }

// COMMON-LABEL: define{{.*}} void @store_little
// LE-NOT: llvm.bswap
// BE: call i32 @llvm.bswap.i32
// COMMON: store i32
void store_little(LittleShared *value, int x) { value->value = x; }

struct Bits {
  unsigned short a : 3;
  unsigned short b : 5;
  unsigned short c : 8;
};

typedef struct Bits
    __attribute__((scalar_storage_order("big-endian"))) BigBits;
typedef struct Bits
    __attribute__((scalar_storage_order("little-endian"))) LittleBits;

// The logical offset follows the typedef view even though both aliases share
// one CGBitFieldInfo cache on the RecordDecl.
// COMMON-LABEL: define{{.*}} i16 @load_big_bits
// LE: call i16 @llvm.bswap.i16
// BE-NOT: llvm.bswap
// COMMON: lshr i16 {{.*}}, 8
// COMMON: and i16 {{.*}}, 31
unsigned short load_big_bits(BigBits *value) { return value->b; }

// COMMON-LABEL: define{{.*}} i16 @load_little_bits
// LE-NOT: llvm.bswap
// BE: call i16 @llvm.bswap.i16
// COMMON: lshr i16 {{.*}}, 3
// COMMON: and i16 {{.*}}, 31
unsigned short load_little_bits(LittleBits *value) { return value->b; }

struct __attribute__((scalar_storage_order("big-endian"))) Tagged {
  int value;
};
typedef struct Tagged
    __attribute__((scalar_storage_order("little-endian"))) LittleOverride;

// COMMON-LABEL: define{{.*}} i32 @load_override
// LE-NOT: llvm.bswap
// BE: call i32 @llvm.bswap.i32
// COMMON: ret i32
int load_override(LittleOverride *value) { return value->value; }

struct Outer {
  BigShared big;
  struct Shared native;
};

// COMMON-LABEL: define{{.*}} i32 @load_nested_big
// LE: call i32 @llvm.bswap.i32
// BE-NOT: llvm.bswap
// COMMON: ret i32
int load_nested_big(struct Outer *value) { return value->big.value; }

// COMMON-LABEL: define{{.*}} i32 @load_nested_native
// COMMON-NOT: llvm.bswap
// COMMON: ret i32
int load_nested_native(struct Outer *value) { return value->native.value; }
