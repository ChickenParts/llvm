// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -O0 -fgnu-volatile-pointer-accesses -emit-llvm %s -o - | FileCheck %s --check-prefix=VOL
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -O0 -fgnu-volatile-pointer-accesses -fno-gnu-volatile-pointer-accesses -emit-llvm %s -o - | FileCheck %s --check-prefix=PLAIN
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -O0 -emit-llvm %s -o - | FileCheck %s --check-prefix=DEFAULT
// RUN: %clang_cc1 -triple m68k-apple-nextstep3.3 -O1 -fgnu-volatile-pointer-accesses -emit-llvm %s -o - | FileCheck %s --check-prefix=M68K-IR
// RUN: %clang_cc1 -triple m68k-apple-nextstep3.3 -O1 -fgnu-volatile-pointer-accesses -S %s -o - | FileCheck %s --check-prefix=M68K-ASM

struct Inner {
  int field;
  int values[4];
  unsigned flags : 3;
};

struct Pair {
  unsigned first;
  unsigned second;
};

struct LargePair {
  unsigned values[8];
};

struct Holder {
  struct Inner *inner;
};

typedef int V4 __attribute__((vector_size(16)));
typedef __complex__ double Complex;

unsigned enabled(unsigned *p) { return !!(*p & 0x01000000); }
unsigned twice(unsigned *p) { unsigned a = *p; return a + *p; }
void writes(unsigned *p) { *p = 1; *p = 2; }
unsigned compound(unsigned *p) { return (*p += 1); }

int pointer_subscript(int *p, int i) { return p[i]; }
int reversed_subscript(int *p, int i) { return i[p]; }
int pointer_to_pointer(int **pp) { return **pp; }
int arrow_member(struct Inner *p) { return p->field; }
int nested_dot(struct Inner *p) { return (*p).values[2]; }
int nested_arrow(struct Holder *p) { return p->inner->values[1]; }
int pointer_array_element(struct Inner *p, int i) {
  return p[i].values[i];
}
int pointer_bitfield(struct Inner *p) { return p->flags; }
int pointer_vector_element(V4 *p, int i) { return (*p)[i]; }
Complex pointer_complex(Complex *p) { return *p; }

// The source pointer value is an address computation input. Reading it is not
// itself a pointer-derived memory access.
int pointer_variable_read(int *p) { return p == 0; }

int global_value;
int direct_objects(int n) {
  int local[4];
  int vla[n];
  local[1] = n;
  vla[1] = n;
  global_value = local[1] + vla[1];
  return global_value;
}

// Forming the address computes a pointer but does not read the designated
// member.
int *address_only(struct Inner *p) { return &p->field; }

// Discarded expressions still perform their scalar or aggregate reads.
void discard_scalar(unsigned *p) { (void)*p; }
void discard_aggregate(struct Pair *p) { (void)*p; }

void copy_aggregate(struct Pair *dst, struct Pair *src) { *dst = *src; }
void copy_aggregate_source_only(struct Pair *src) {
  struct Pair dst;
  dst = *src;
}
void copy_aggregate_destination_only(struct Pair *dst) {
  struct Pair src = {1, 2};
  *dst = src;
}
void copy_aggregate_local_control(void) {
  struct Pair dst, src = {1, 2};
  dst = src;
}
struct Pair make_pair(void);
void register_call_result_to_pointer_destination(struct Pair *dst) {
  *dst = make_pair();
}
struct LargePair make_large_pair(void);
void sret_call_result_to_pointer_destination(struct LargePair *dst) {
  *dst = make_large_pair();
}

void explicit_builtins(struct Pair *dst, struct Pair *src) {
  __builtin_memcpy(dst, src, sizeof(*dst));
  __builtin_memset(dst, 0, sizeof(*dst));
}

_Atomic(int) pointer_atomic_load(_Atomic(int) *p) { return *p; }
void pointer_atomic_store(_Atomic(int) *p, int value) { *p = value; }
int explicit_atomic_builtin(int *p) {
  return __atomic_fetch_add(p, 1, __ATOMIC_RELEASE);
}

_Static_assert(__builtin_types_compatible_p(__typeof__(*(int *)0), int),
               "the mode must not change source expression types");

// VOL-LABEL: define{{.*}} i32 @enabled(
// VOL: load volatile i32
// VOL-LABEL: define{{.*}} i32 @twice(
// VOL: load volatile i32
// VOL: load volatile i32
// VOL-LABEL: define{{.*}} void @writes(
// VOL: store volatile i32 1
// VOL: store volatile i32 2
// VOL-LABEL: define{{.*}} i32 @compound(
// VOL: load volatile i32
// VOL: store volatile i32
// VOL-LABEL: define{{.*}} i32 @pointer_subscript(
// VOL: load volatile i32
// VOL-LABEL: define{{.*}} i32 @reversed_subscript(
// VOL: load volatile i32
// VOL-LABEL: define{{.*}} i32 @pointer_to_pointer(
// VOL: load ptr, ptr %pp.addr
// VOL: load volatile ptr
// VOL: load volatile i32
// VOL-LABEL: define{{.*}} i32 @arrow_member(
// VOL: load volatile i32
// VOL-LABEL: define{{.*}} i32 @nested_dot(
// VOL: load volatile i32
// VOL-LABEL: define{{.*}} i32 @nested_arrow(
// VOL: load volatile ptr
// VOL: load volatile i32
// VOL-LABEL: define{{.*}} i32 @pointer_array_element(
// VOL: load volatile i32
// VOL-LABEL: define{{.*}} i32 @pointer_bitfield(
// VOL: load volatile i{{[0-9]+}}
// VOL-LABEL: define{{.*}} i32 @pointer_vector_element(
// VOL: load volatile <4 x i32>
// VOL-LABEL: define{{.*}} { double, double } @pointer_complex(
// VOL: load volatile double
// VOL: load volatile double
// VOL-LABEL: define{{.*}} i32 @pointer_variable_read(
// VOL: load ptr, ptr %p.addr
// VOL-NOT: load volatile
// VOL-LABEL: define{{.*}} i32 @direct_objects(
// VOL-NOT: volatile
// VOL-LABEL: define{{.*}} ptr @address_only(
// VOL-NOT: load volatile
// VOL-LABEL: define{{.*}} void @discard_scalar(
// VOL: load volatile i32
// VOL-LABEL: define{{.*}} void @discard_aggregate(
// VOL: call void @llvm.memcpy{{.*}}i1 true
// VOL-LABEL: define{{.*}} void @copy_aggregate(
// VOL: call void @llvm.memcpy{{.*}}i1 true
// VOL-LABEL: define{{.*}} void @copy_aggregate_source_only(
// VOL: call void @llvm.memcpy{{.*}}i1 true
// VOL-LABEL: define{{.*}} void @copy_aggregate_destination_only(
// VOL: call void @llvm.memcpy{{.*}}i1 true
// VOL-LABEL: define{{.*}} void @copy_aggregate_local_control(
// VOL: call void @llvm.memcpy{{.*}}i1 false
// VOL-LABEL: define{{.*}} void @register_call_result_to_pointer_destination(
// VOL: call i64 @make_pair
// VOL: call void @llvm.memcpy{{.*}}i1 true
// VOL-LABEL: define{{.*}} void @sret_call_result_to_pointer_destination(
// VOL: call void @make_large_pair
// VOL: call void @llvm.memcpy{{.*}}i1 true
// VOL-LABEL: define{{.*}} void @explicit_builtins(
// VOL: call void @llvm.memcpy{{.*}}i1 false
// VOL: call void @llvm.memset{{.*}}i1 false
// VOL-LABEL: define{{.*}} i32 @pointer_atomic_load(
// VOL: load atomic volatile i32{{.*}} seq_cst
// VOL-LABEL: define{{.*}} void @pointer_atomic_store(
// VOL: store atomic volatile i32 {{.*}}, ptr {{.*}} seq_cst
// VOL-LABEL: define{{.*}} i32 @explicit_atomic_builtin(
// VOL: atomicrmw add ptr {{.*}}, i32 {{.*}} release
// VOL-NOT: atomicrmw volatile

// PLAIN-LABEL: define{{.*}} i32 @enabled(
// PLAIN: load i32
// PLAIN-NOT: load volatile
// DEFAULT-LABEL: define{{.*}} i32 @enabled(
// DEFAULT: load i32
// DEFAULT-NOT: load volatile
// M68K-IR-LABEL: define{{.*}} i32 @enabled(
// M68K-IR: load volatile i32
// M68K-IR-LABEL: define{{.*}} i32 @twice(
// M68K-IR: load volatile i32
// M68K-IR: load volatile i32
// M68K-IR-LABEL: define{{.*}} void @writes(
// M68K-IR: store volatile i32 1
// M68K-IR: store volatile i32 2
// M68K-ASM-LABEL: {{_?}}enabled:
// M68K-ASM: move.l
// M68K-ASM-NOT: move.b
// M68K-ASM-LABEL: {{_?}}twice:
