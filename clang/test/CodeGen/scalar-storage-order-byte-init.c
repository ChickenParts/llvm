// RUN: %clang_cc1 -std=gnu23 -triple x86_64-unknown-linux-gnu -emit-llvm -o - %s | FileCheck %s
// RUN: %clang_cc1 -std=gnu23 -triple ia16-pc-msdos -emit-llvm -o - %s | FileCheck %s
// RUN: %clang_cc1 -std=gnu23 -triple m68k-unknown-linux-gnu -DTEST_BIG_TARGET -emit-llvm -o - %s | FileCheck %s
//
// A byte (including bool's memory representation) has no byte order. In
// particular, constant initialization must not call APInt::byteSwap on i8.
// Wider scalar fields must still be swapped, and nested records retain their
// own order rather than inheriting the enclosing record's order.

#ifdef TEST_BIG_TARGET
#define REVERSE_ORDER "little-endian"
#else
#define REVERSE_ORDER "big-endian"
#endif

struct __attribute__((packed, scalar_storage_order(REVERSE_ORDER))) Wire {
  unsigned char byte;
  signed char negative;
  bool flag;
  unsigned short word;
  __UINT32_TYPE__ dword;
  unsigned long long wide;
  unsigned char bytes[2][2];
  struct __attribute__((packed)) Native {
    unsigned short word;
    unsigned char byte;
  } nested[2];
};

#define INITIALIZER {0x12, -2, true, 0x3456, 0x12345678, 0x0102030405060708ULL, \
                     {{0x21, 0x43}, {0x65, 0x7f}}, \
                     {{0x1234, 0x56}, {0x789a, 0xbc}}}

// CHECK: @wire = {{.*}}global %struct.Wire <{ i8 18, i8 -2, i8 1, i16 22068, i32 2018915346, i64 578437695752307201,
// CHECK-SAME: c"!C"
// CHECK-SAME: c"e\7F"
// CHECK-SAME: %struct.Native <{ i16 4660, i8 86 }>
// CHECK-SAME: %struct.Native <{ i16 30874, i8 -68 }>
struct Wire wire = INITIALIZER;

// Exercise the automatic aggregate constant-initializer path as well.
extern void consume(const void *);
void local(void) {
  struct Wire value = INITIALIZER;
  consume(&value);
}

#ifdef BYTE_ORACLE
// Run manually on a little-endian host with -DBYTE_ORACLE. Compare raw bytes,
// not field reads, so a matching erroneous load cannot hide incorrect storage.
void consume(const void *p) { (void)p; }
int main(void) {
  static const unsigned char expected[] = {
    0x12, 0xfe, 1, 0x34, 0x56, 0x12, 0x34, 0x56, 0x78,
    1, 2, 3, 4, 5, 6, 7, 8,
    0x21, 0x43, 0x65, 0x7f, 0x34, 0x12, 0x56, 0x9a, 0x78, 0xbc
  };
  struct Wire automatic = INITIALIZER;
  const unsigned char *global_bytes = (const unsigned char *)&wire;
  const unsigned char *local_bytes = (const unsigned char *)&automatic;
  static_assert(sizeof expected == sizeof wire);
  for (unsigned i = 0; i < sizeof expected; ++i)
    if (global_bytes[i] != expected[i] || local_bytes[i] != expected[i])
      return i + 1;
  return 0;
}
#endif
