// RUN: %clang_cc1 -std=c11 -triple armv7-none-eabi -target-abi aapcs -O0 -emit-llvm -o /dev/null %s
// RUN: %clang_cc1 -std=c11 -triple armv7-none-eabi -target-abi aapcs -O2 -emit-llvm -o /dev/null %s
// RUN: %clang_cc1 -std=c11 -triple powerpc64-unknown-linux-gnu -O0 -emit-llvm -o /dev/null %s
// RUN: %clang_cc1 -std=c11 -triple powerpc64-unknown-linux-gnu -O2 -emit-llvm -o /dev/null %s

struct __attribute__((scalar_storage_order("big-endian"))) BigVolatileBits {
  volatile unsigned int prefix : 3;
  volatile unsigned int across_bytes : 17;
  volatile unsigned int suffix : 12;
};

struct __attribute__((scalar_storage_order("little-endian"))) LittleVolatileBits {
  volatile unsigned int prefix : 3;
  volatile unsigned int across_bytes : 17;
  volatile unsigned int suffix : 12;
};

struct __attribute__((packed, scalar_storage_order("big-endian"))) PackedBits {
  volatile unsigned short first : 5;
  volatile unsigned short crossing : 10;
  volatile unsigned short last : 1;
};

unsigned int read_big(volatile struct BigVolatileBits *value) {
  return value->prefix + value->across_bytes + value->suffix;
}

void write_big(volatile struct BigVolatileBits *value, unsigned int input) {
  value->prefix = input;
  value->across_bytes = input >> 3;
  value->suffix = input >> 20;
}

unsigned int read_little(volatile struct LittleVolatileBits *value) {
  return value->prefix + value->across_bytes + value->suffix;
}

void write_little(volatile struct LittleVolatileBits *value,
                  unsigned int input) {
  value->prefix = input;
  value->across_bytes = input >> 3;
  value->suffix = input >> 20;
}

unsigned int update_packed(volatile struct PackedBits *value,
                           unsigned int input) {
  unsigned int old = value->crossing;
  value->crossing = input;
  return old;
}
