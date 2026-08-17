// RUN: %clang_cc1 -std=c11 -fsyntax-only -Wscalar-storage-order -verify %s

struct __attribute__((scalar_storage_order("big-endian"))) AtomicFields {
  _Atomic(unsigned int) value;
  _Atomic(unsigned int) values[2];
};

unsigned int direct_operations(struct AtomicFields *object) {
  unsigned int old = object->value++;
  object->value += 4;
  return old + object->value;
}

_Atomic(unsigned int) *take_atomic_address(struct AtomicFields *object) {
  return &object->value; // expected-error {{cannot take address of scalar with reverse storage order}}
}

void take_atomic_array_address(struct AtomicFields *object) {
  (void)&object->values; // expected-warning {{address of array with reverse scalar storage order requested}}
  (void)&object->values[0]; // expected-error {{cannot take address of scalar with reverse storage order}}
}

unsigned int builtin_load(struct AtomicFields *object) {
  return __c11_atomic_load(&object->value, __ATOMIC_SEQ_CST); // expected-error {{cannot take address of scalar with reverse storage order}}
}

void builtin_store(struct AtomicFields *object, unsigned int value) {
  __c11_atomic_store(&object->value, value, __ATOMIC_SEQ_CST); // expected-error {{cannot take address of scalar with reverse storage order}}
}
