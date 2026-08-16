// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -fsyntax-only -verify %s

struct Shared {
  int value;
  int array[2];
};

typedef struct Shared
    __attribute__((scalar_storage_order("big-endian"))) BigShared;
typedef struct Shared
    __attribute__((scalar_storage_order("big-endian"))) AlsoBigShared;
typedef struct Shared
    __attribute__((scalar_storage_order("little-endian"))) LittleShared;
typedef struct Shared NativeShared;

void take_big(BigShared value); // expected-note {{passing argument to parameter 'value' here}}
void take_little(LittleShared value);

BigShared return_big(BigShared value) { return value; }
LittleShared return_little(LittleShared value) { return value; }

BigShared bad_return(LittleShared value) {
  return value; // expected-error {{incompatible}}
}

void aggregate_compatibility(BigShared *big, AlsoBigShared *also_big,
                             LittleShared *little, NativeShared *native) {
  *big = *also_big;
  *little = *native;
  *native = *little;

  *big = *little; // expected-error {{incompatible}}
  *little = *big; // expected-error {{incompatible}}
  *big = *native; // expected-error {{incompatible}}

  BigShared good = *also_big;
  LittleShared native_good = *native;
  BigShared bad = *little; // expected-error {{incompatible}}

  take_big(*also_big);
  take_little(*native);
  take_big(*little); // expected-error {{incompatible}}

  (void)good;
  (void)native_good;
  (void)bad;
}

void pointer_compatibility(BigShared *big, AlsoBigShared *also_big,
                           LittleShared *little, NativeShared *native) {
  BigShared *same = also_big;
  LittleShared *native_same = native;
  BigShared *different1 = little; // expected-warning {{incompatible scalar storage order}}
  LittleShared *different2 = big; // expected-warning {{incompatible scalar storage order}}

  (void)same;
  (void)native_same;
  (void)different1;
  (void)different2;
}

void address_rules(BigShared *big, LittleShared *little) {
  int *bad_scalar = &big->value; // expected-error {{cannot take address of scalar with reverse storage order}}
  int (*bad_array)[2] = &big->array; // expected-warning {{address of array with reverse scalar storage order requested}}
  int *bad_decay = big->array; // expected-warning {{address of array with reverse scalar storage order requested}}
  int element = big->array[1];

  int *native_scalar = &little->value;
  int (*native_array)[2] = &little->array;

  (void)bad_scalar;
  (void)bad_array;
  (void)bad_decay;
  (void)element;
  (void)native_scalar;
  (void)native_array;
}

// An outer typedef view overrides an inner typedef or record order without
// changing the shared RecordDecl.
typedef BigShared
    __attribute__((scalar_storage_order("little-endian"))) LittleOverride;
typedef LittleShared
    __attribute__((scalar_storage_order("big-endian"))) BigOverride;

void override_rules(LittleOverride *little, BigOverride *big) {
  int *native = &little->value;
  int *reverse = &big->value; // expected-error {{cannot take address of scalar with reverse storage order}}
  (void)native;
  (void)reverse;
}
