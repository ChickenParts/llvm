// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=c23 -Wno-initializer-overrides -fsyntax-only -verify=expected,le %s
// RUN: %clang_cc1 -triple powerpc64-unknown-linux-gnu -std=c23 -Wno-initializer-overrides -fsyntax-only -verify=expected,be %s

int target;

struct __attribute__((scalar_storage_order("big-endian"))) BigPointer {
  int *pointer;
};

struct __attribute__((scalar_storage_order("little-endian"))) LittlePointer {
  int *pointer;
};

struct __attribute__((scalar_storage_order("big-endian"))) BigPointerArray {
  int *pointers[2];
};

struct __attribute__((scalar_storage_order("little-endian")))
    LittlePointerArray {
  int *pointers[2];
};

struct __attribute__((scalar_storage_order("big-endian")))
    BigPointerWithValue {
  int *pointer;
  int value;
};

struct __attribute__((scalar_storage_order("little-endian")))
    LittlePointerWithValue {
  int *pointer;
  int value;
};

struct NativePointer {
  int *pointer;
};

struct __attribute__((scalar_storage_order("big-endian"))) BigOuterNative {
  struct NativePointer nested;
};

struct __attribute__((scalar_storage_order("little-endian")))
    LittleOuterNative {
  struct NativePointer nested;
};

struct NativeOuterBig {
  struct BigPointer nested;
};

struct NativeOuterLittle {
  struct LittlePointer nested;
};

struct NativeOuterBigUpdate {
  struct BigPointerWithValue nested;
};

struct NativeOuterLittleUpdate {
  struct LittlePointerWithValue nested;
};

// GCC rejects non-null relocatable pointer fields only when the containing
// record view has reverse scalar storage order.
struct BigPointer global_big = {&target}; // le-error {{initializer element is not a compile-time constant}}
struct LittlePointer global_little = {&target}; // be-error {{initializer element is not a compile-time constant}}

struct BigPointerArray global_big_array = {
    {0, &target}}; // le-error {{initializer element is not a compile-time constant}}
struct LittlePointerArray global_little_array = {
    {0, &target}}; // be-error {{initializer element is not a compile-time constant}}

// A designated update has a complete base aggregate plus an updater. The
// inherited pointer in the base must still be checked even when only a later
// scalar member is overridden.
struct NativeOuterBigUpdate global_big_update = {
    (struct BigPointerWithValue){
        &target, // le-error {{initializer element is not a compile-time constant}}
        0},
    .nested.value = 1};
struct NativeOuterLittleUpdate global_little_update = {
    (struct LittlePointerWithValue){
        &target, // be-error {{initializer element is not a compile-time constant}}
        0},
    .nested.value = 1};

// Null pointer constants remain valid, including C23 nullptr.
struct BigPointer global_big_null = {0};
struct BigPointer global_big_nullptr = {nullptr};
struct LittlePointer global_little_null = {0};
struct LittlePointer global_little_nullptr = {nullptr};

// An enclosing reverse-order record does not propagate into a nested native
// record. Conversely, a reverse-order nested record retains its own rule.
struct BigOuterNative global_big_native = {{&target}};
struct LittleOuterNative global_little_native = {{&target}};
struct NativeOuterBig global_nested_big = {
    {&target}}; // le-error {{initializer element is not a compile-time constant}}
struct NativeOuterLittle global_nested_little = {
    {&target}}; // be-error {{initializer element is not a compile-time constant}}

void automatic_initializers_are_valid(void) {
  struct BigPointer big = {&target};
  struct LittlePointer little = {&target};
  struct BigPointerArray big_array = {{0, &target}};
  struct LittlePointerArray little_array = {{0, &target}};
  struct NativeOuterBigUpdate big_update = {
      (struct BigPointerWithValue){&target, 0}, .nested.value = 1};
  struct NativeOuterLittleUpdate little_update = {
      (struct LittlePointerWithValue){&target, 0}, .nested.value = 1};
  (void)big;
  (void)little;
  (void)big_array;
  (void)little_array;
  (void)big_update;
  (void)little_update;
}

void static_local_initializers_are_restricted(void) {
  static struct BigPointer big = {
      &target}; // le-error {{initializer element is not a compile-time constant}}
  static struct LittlePointer little = {
      &target}; // be-error {{initializer element is not a compile-time constant}}
  (void)big;
  (void)little;
}
