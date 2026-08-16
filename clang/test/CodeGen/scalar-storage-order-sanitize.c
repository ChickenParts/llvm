// RUN: %clang_cc1 -std=c11 -triple x86_64-unknown-linux-gnu -O0 -fsanitize=bool,enum -emit-llvm -o /dev/null %s
// RUN: %clang_cc1 -std=c11 -triple x86_64-unknown-linux-gnu -O2 -fsanitize=bool,enum -emit-llvm -o /dev/null %s
// RUN: %clang_cc1 -std=c11 -triple powerpc64-unknown-linux-gnu -O0 -fsanitize=bool,enum -emit-llvm -o /dev/null %s
// RUN: %clang_cc1 -std=c11 -triple powerpc64-unknown-linux-gnu -O2 -fsanitize=bool,enum -emit-llvm -o /dev/null %s

enum Mode { ModeZero, ModeOne, ModeTwo };

struct __attribute__((scalar_storage_order("big-endian"))) BigEndianValues {
  _Bool flag;
  enum Mode mode;
  _Atomic(enum Mode) atomic_mode;
};

struct __attribute__((scalar_storage_order("little-endian"))) LittleEndianValues {
  _Bool flag;
  enum Mode mode;
  _Atomic(enum Mode) atomic_mode;
};

int read_big(struct BigEndianValues *value) {
  return value->flag + value->mode + value->atomic_mode;
}

int read_little(struct LittleEndianValues *value) {
  return value->flag + value->mode + value->atomic_mode;
}
