// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -O2 -emit-llvm -o - %s | FileCheck %s --check-prefix=LE
// RUN: %clang_cc1 -triple powerpc64-unknown-linux-gnu -O2 -emit-llvm -o - %s | FileCheck %s --check-prefix=BE

struct Shared {
  unsigned value;
};

typedef struct Shared
    __attribute__((scalar_storage_order("big-endian"))) BigShared;
typedef struct Shared
    __attribute__((scalar_storage_order("little-endian"))) LittleShared;

BigShared big_constant = {0x01020304U};
LittleShared little_constant = {0x01020304U};

// LE: @big_constant ={{.*}} global %struct.Shared { i32 67305985 }
// LE: @little_constant ={{.*}} global %struct.Shared { i32 16909060 }
// BE: @big_constant ={{.*}} global %struct.Shared { i32 16909060 }
// BE: @little_constant ={{.*}} global %struct.Shared { i32 67305985 }

struct __attribute__((scalar_storage_order("big-endian"))) Tagged {
  unsigned value;
};
typedef struct Tagged
    __attribute__((scalar_storage_order("little-endian"))) LittleOverride;

LittleOverride override_constant = {0x01020304U};

// LE: @override_constant ={{.*}} global %struct.Tagged { i32 16909060 }
// BE: @override_constant ={{.*}} global %struct.Tagged { i32 67305985 }

struct Outer {
  BigShared big;
  LittleShared little;
  struct Shared native;
};

struct Outer nested_constant = {
    {0x01020304U}, {0x01020304U}, {0x01020304U}};

// LE: @nested_constant ={{.*}} global %struct.Outer { %struct.Shared { i32 67305985 }, %struct.Shared { i32 16909060 }, %struct.Shared { i32 16909060 } }
// BE: @nested_constant ={{.*}} global %struct.Outer { %struct.Shared { i32 16909060 }, %struct.Shared { i32 67305985 }, %struct.Shared { i32 16909060 } }

struct Bits {
  unsigned short a : 3;
  unsigned short b : 5;
  unsigned short c : 8;
};

typedef struct Bits
    __attribute__((scalar_storage_order("big-endian"))) BigBits;
typedef struct Bits
    __attribute__((scalar_storage_order("little-endian"))) LittleBits;

static const BigBits big_bits = {1, 2, 3};
static const LittleBits little_bits = {1, 2, 3};

// The representation bytes are 22 03 for the big-endian view and 11 03 for
// the little-endian view. Reading them as a native unsigned short therefore
// produces a target-dependent numeric value.
// LE-LABEL: define{{.*}} i32 @raw_big_bits
// LE: ret i32 802
// BE-LABEL: define{{.*}} i32 @raw_big_bits
// BE: ret i32 8707
unsigned raw_big_bits(void) {
  unsigned short raw;
  __builtin_memcpy(&raw, &big_bits, sizeof(raw));
  return raw;
}

// LE-LABEL: define{{.*}} i32 @raw_little_bits
// LE: ret i32 785
// BE-LABEL: define{{.*}} i32 @raw_little_bits
// BE: ret i32 4355
unsigned raw_little_bits(void) {
  unsigned short raw;
  __builtin_memcpy(&raw, &little_bits, sizeof(raw));
  return raw;
}

struct __attribute__((scalar_storage_order("big-endian"))) TaggedBits {
  unsigned short a : 3;
  unsigned short b : 5;
  unsigned short c : 8;
};
typedef struct TaggedBits
    __attribute__((scalar_storage_order("little-endian")))
        LittleBitsOverride;

static const LittleBitsOverride override_bits = {1, 2, 3};

// LE-LABEL: define{{.*}} i32 @raw_override_bits
// LE: ret i32 785
// BE-LABEL: define{{.*}} i32 @raw_override_bits
// BE: ret i32 4355
unsigned raw_override_bits(void) {
  unsigned short raw;
  __builtin_memcpy(&raw, &override_bits, sizeof(raw));
  return raw;
}
