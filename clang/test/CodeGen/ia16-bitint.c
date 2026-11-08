// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=small -std=c23 -S -emit-llvm -o - %s | FileCheck %s --check-prefix=IR
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=small -std=c23 -S -o - %s | FileCheck %s --check-prefix=ASM
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=tiny -std=c23 -S -o /dev/null %s
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=small -std=c23 -S -o /dev/null %s
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=medium -std=c23 -S -o /dev/null %s
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=compact -std=c23 -S -o /dev/null %s
// RUN: %clang --target=ia16-pc-msdos -march=8086 -mmemory-model=large -std=c23 -S -o /dev/null %s

typedef __builtin_va_list va_list;

struct __attribute__((scalar_storage_order("big-endian"))) BE12 {
  unsigned _BitInt(12) value;
};

struct __attribute__((scalar_storage_order("big-endian"))) BE20 {
  unsigned _BitInt(20) value;
};

struct BitFields {
  _BitInt(12) signed12;
  unsigned _BitInt(20) unsigned20;
};

_Static_assert(sizeof(struct BitFields) == 6,
               "IA16 BitInt fields retain their byte storage sizes");

// IR-LABEL: define{{.*}} @add_u12(
// IR: add i12
// IR: ret i12
unsigned _BitInt(12) add_u12(unsigned _BitInt(12) x,
                              unsigned _BitInt(12) y) {
  return x + y;
}

// IR-LABEL: define{{.*}} @add_u20(
// IR: add i20
// IR: ret i20
unsigned _BitInt(12) call_add_u12(unsigned _BitInt(12) x,
                                  unsigned _BitInt(12) y) {
  return add_u12(x, y);
}

unsigned _BitInt(20) add_u20(unsigned _BitInt(20) x,
                              unsigned _BitInt(20) y) {
  return x + y;
}

// IR-LABEL: define{{.*}} @extend_s12_to_s20(
// IR: sext i12 {{.*}} to i20
// IR: ret i20
_BitInt(20) extend_s12_to_s20(_BitInt(12) value) { return value; }

// IR-LABEL: define{{.*}} @load_be12(
// IR: call addrspace(1) i16 @llvm.bswap.i16
unsigned _BitInt(12) load_be12(const struct BE12 *p) { return p->value; }

// IR-LABEL: define{{.*}} @load_be20(
// IR: call addrspace(1) i32 @llvm.bswap.i32
unsigned _BitInt(20) load_be20(const struct BE20 *p) { return p->value; }

// IR-LABEL: define{{.*}} @store_be20(
// IR: call addrspace(1) i32 @llvm.bswap.i32
void store_be20(struct BE20 *p, unsigned _BitInt(20) value) {
  p->value = value;
}

// An IA16 value wider than the native 64-bit ABI result uses memory for both
// the argument and return value. The backend still lowers this on 8086.
// IR-LABEL: define{{.*}} @identity_u65(
// IR-SAME: sret(i80)
// IR-SAME: byval(i80)
unsigned _BitInt(65) identity_u65(unsigned _BitInt(65) value) {
  return value;
}

unsigned _BitInt(65) call_identity_u65(unsigned _BitInt(65) value) {
  return identity_u65(value);
}

// IR-LABEL: define{{.*}} @add_u128(
// IR-SAME: sret(i128)
// IR-SAME: byval(i128)
// IR-SAME: byval(i128)
// IR: add i128
unsigned _BitInt(128) add_u128(unsigned _BitInt(128) x,
                                unsigned _BitInt(128) y) {
  return x + y;
}

// IR-LABEL: define{{.*}} @mul_u128(
// IR: mul i128
unsigned _BitInt(128) mul_u128(unsigned _BitInt(128) x,
                                unsigned _BitInt(128) y) {
  return x * y;
}

// IR-LABEL: define{{.*}} @div_u128(
// IR: udiv i128
unsigned _BitInt(128) div_u128(unsigned _BitInt(128) x,
                                unsigned _BitInt(128) y) {
  return x / y;
}

// IR-LABEL: define{{.*}} @rem_u128(
// IR: urem i128
unsigned _BitInt(128) rem_u128(unsigned _BitInt(128) x,
                                unsigned _BitInt(128) y) {
  return x % y;
}

// IR-LABEL: define{{.*}} @div_s128(
// IR: sdiv i128
_BitInt(128) div_s128(_BitInt(128) x, _BitInt(128) y) { return x / y; }

// IR-LABEL: define{{.*}} @rem_s128(
// IR: srem i128
_BitInt(128) rem_s128(_BitInt(128) x, _BitInt(128) y) { return x % y; }

// IR-LABEL: define{{.*}} @shl_u128(
// IR: shl i128
unsigned _BitInt(128) shl_u128(unsigned _BitInt(128) x, unsigned short y) {
  return x << y;
}

// IR-LABEL: define{{.*}} @lshr_u128(
// IR: lshr i128
unsigned _BitInt(128) lshr_u128(unsigned _BitInt(128) x,
                                unsigned short y) {
  return x >> y;
}

// IR-LABEL: define{{.*}} @ashr_s128(
// IR: ashr i128
_BitInt(128) ashr_s128(_BitInt(128) x, unsigned short y) { return x >> y; }

// The backend implements these operations without TI runtime helpers. It uses
// the maintained 64-bit IA16 multiply helper for 128-bit multiplication.
// ASM-NOT: __multi3
// ASM-NOT: __divti3
// ASM-NOT: __udivti3
// ASM-NOT: __modti3
// ASM-NOT: __umodti3
// ASM-LABEL: mul_u128:
// ASM-NOT: __multi3
// ASM-NOT: __divti3
// ASM-NOT: __udivti3
// ASM-NOT: __modti3
// ASM-NOT: __umodti3
// ASM: callw __muldi3
// ASM-NOT: __multi3
// ASM-NOT: __divti3
// ASM-NOT: __udivti3
// ASM-NOT: __modti3
// ASM-NOT: __umodti3

extern void consume(int count, ...);

// IR-LABEL: define{{.*}} @pass_varargs(
// IR-SAME: byval(i80)
// IR: call addrspace(1) void (i16, ...) @consume
// IR-SAME: byval(i80)
void pass_varargs(unsigned _BitInt(20) direct,
                  unsigned _BitInt(65) indirect) {
  consume(2, direct, indirect);
}

unsigned _BitInt(20) read_varargs(int count, ...) {
  va_list args;
  __builtin_va_start(args, count);
  unsigned _BitInt(20) direct =
      __builtin_va_arg(args, unsigned _BitInt(20));
  unsigned _BitInt(65) indirect =
      __builtin_va_arg(args, unsigned _BitInt(65));
  __builtin_va_end(args);
  return direct + (unsigned _BitInt(20))indirect;
}

// IR-LABEL: define{{.*}} @copy_fields(
// IR-SAME: sret(%struct.BitFields)
// IR-SAME: byval(%struct.BitFields)
// IR: call addrspace(1) void @llvm.memcpy.p2.p0.i16
// IR-SAME: i16 6
struct BitFields copy_fields(struct BitFields value) { return value; }

struct BitFields call_copy_fields(struct BitFields value) {
  return copy_fields(value);
}
