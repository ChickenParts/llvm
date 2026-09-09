// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=c11 -fsyntax-only -verify %s
// RUN: %clang_cc1 -triple powerpc64-unknown-linux-gnu -std=c11 -fsyntax-only -verify %s

#if __BYTE_ORDER__ == __ORDER_LITTLE_ENDIAN__
#define REVERSE_ORDER __attribute__((scalar_storage_order("big-endian")))
#else
#define REVERSE_ORDER __attribute__((scalar_storage_order("little-endian")))
#endif

struct reverse_record {
  int value;
} REVERSE_ORDER;

// Reserved identifiers are still user functions when they do not identify a
// real Clang builtin. Their argument conversions must not receive the raw-object
// builtin exemption.
void __builtin_passthrough(void *);

void test(struct reverse_record *record) {
  __builtin_passthrough(record); // expected-warning {{incompatible scalar storage order}}
}

void *__builtin_user_result(void);
#define USER_BUILTIN_CALL(Value) __builtin_passthrough(Value)

void test_macro_and_result(struct reverse_record *record) {
  USER_BUILTIN_CALL(record); // expected-warning {{incompatible scalar storage order}}
  struct reverse_record *converted = __builtin_user_result(); // expected-warning {{incompatible scalar storage order}}
  (void)converted;

  // Explicit casts and null pointers retain their usual exemptions.
  __builtin_passthrough((void *)record);
  __builtin_passthrough((void *)0);
  struct reverse_record *null_record = (void *)0;
  (void)null_record;
}
