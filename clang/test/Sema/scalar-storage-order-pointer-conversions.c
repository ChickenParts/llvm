// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -fsyntax-only -verify=le %s
// RUN: %clang_cc1 -triple powerpc64-unknown-linux-gnu -fsyntax-only -verify=be %s
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -fsyntax-only -Wno-scalar-storage-order -verify=disabled %s
// RUN: %clang_cc1 -std=c23 -triple x86_64-unknown-linux-gnu -fsyntax-only -verify=le,c23 %s
// RUN: %clang_cc1 -std=c23 -triple powerpc64-unknown-linux-gnu -fsyntax-only -verify=be,c23 %s

struct __attribute__((scalar_storage_order("big-endian"))) BigEndian {
  int value;
};

struct __attribute__((scalar_storage_order("little-endian"))) LittleEndian {
  int value;
};

struct Native {
  int value;
};

extern int consume_object(void *);
extern void *allocate_object(unsigned long) __attribute__((malloc));

int incompatible_call_big(struct BigEndian *value) {
  return consume_object(value); // le-warning {{incompatible scalar storage order}}
}

int incompatible_call_little(struct LittleEndian *value) {
  return consume_object(value); // be-warning {{incompatible scalar storage order}}
}

void incompatible_assignment(struct BigEndian *big,
                             struct LittleEndian *little) {
  void *p;
  p = big; // le-warning {{incompatible scalar storage order}}
  p = little; // be-warning {{incompatible scalar storage order}}
  (void)p;
}

void incompatible_initialization(struct BigEndian *big,
                                 struct LittleEndian *little) {
  void *p1 = big; // le-warning {{incompatible scalar storage order}}
  void *p2 = little; // be-warning {{incompatible scalar storage order}}
  (void)p1;
  (void)p2;
}

void *incompatible_return_big(struct BigEndian *value) {
  return value; // le-warning {{incompatible scalar storage order}}
}

void *incompatible_return_little(struct LittleEndian *value) {
  return value; // be-warning {{incompatible scalar storage order}}
}

// Native-order records and records explicitly using the target order are
// compatible with void pointers.
void compatible_native(struct Native *native, struct BigEndian *big,
                       struct LittleEndian *little) {
  void *p = native;
#if __BYTE_ORDER__ == __ORDER_LITTLE_ENDIAN__
  p = little;
#else
  p = big;
#endif
  (void)p;
}

// Null pointer constants are compatible with either effective storage order.
struct BigEndian *null_big_explicit = (void *)0;
struct LittleEndian *null_little_explicit = (void *)0;
#define NULL_POINTER ((void *)0)
struct BigEndian *null_big_macro = NULL_POINTER;
struct LittleEndian *null_little_macro = NULL_POINTER;

#if defined(__STDC_VERSION__) && __STDC_VERSION__ >= 202000L
struct BigEndian *null_big_c23 = nullptr;
struct LittleEndian *null_little_c23 = nullptr;
#endif

// Builtins that deliberately move object representations do not diagnose their
// void-pointer argument conversions.
void builtin_copy(struct BigEndian *big, struct LittleEndian *little) {
  __builtin_memcpy(big, little, sizeof(*big));
}

// GCC exempts malloc-like calls for assignment and initialization because the
// returned storage has no prior scalar storage order.
void allocation_is_untyped(struct BigEndian **big_out,
                           struct LittleEndian **little_out) {
  struct BigEndian *big = allocate_object(sizeof(*big));
  struct LittleEndian *little = allocate_object(sizeof(*little));
  *big_out = allocate_object(sizeof(**big_out));
  *little_out = allocate_object(sizeof(**little_out));
  (void)big;
  (void)little;
}

// The malloc exemption does not apply to a function's declared return type.
struct BigEndian *return_allocated_big(void) {
  return allocate_object(sizeof(struct BigEndian)); // le-warning {{incompatible scalar storage order}}
}

struct LittleEndian *return_allocated_little(void) {
  return allocate_object(sizeof(struct LittleEndian)); // be-warning {{incompatible scalar storage order}}
}
