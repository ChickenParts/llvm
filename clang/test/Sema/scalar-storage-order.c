// RUN: %clang_cc1 -fsyntax-only -Wscalar-storage-order -verify %s

typedef int v4i __attribute__((vector_size(16)));
typedef int int_array[4];

struct Inner {
  int i;
};

struct __attribute__((scalar_storage_order("big-endian"))) S {
  int i;
  int arr[4];
  int matrix[2][4];
  int_array typedef_arr;
  int *p;
  int *ptrs[2];
  v4i v;
  int _Complex z;
  struct Inner inner;
};

void takes_int_pointer(int *);

void address_rules(struct S *s) {
  int *p1 = &s->i; // expected-error {{cannot take address of scalar with reverse storage order}}
  int *p2 = &s->arr[1]; // expected-error {{cannot take address of scalar with reverse storage order}}
  int *p3 = &s->typedef_arr[1]; // expected-error {{cannot take address of scalar with reverse storage order}}
  int _Complex *p4 = &s->z; // expected-error {{cannot take address of scalar with reverse storage order}}

  int (*a1)[4] = &s->arr; // expected-warning {{address of array with reverse scalar storage order requested}}
  int (*a2)[4] = &s->typedef_arr; // expected-warning {{address of array with reverse scalar storage order requested}}
  int *a3 = s->arr; // expected-warning {{address of array with reverse scalar storage order requested}}
  int *a4 = s->matrix[1]; // expected-warning {{address of array with reverse scalar storage order requested}}
  takes_int_pointer(s->arr); // expected-warning {{address of array with reverse scalar storage order requested}}

  // Array decay used only to implement subscripting does not request an
  // externally usable address and therefore must not warn.
  int e1 = s->arr[1];
  int e2 = (s->arr)[1];
  int e3 = 1[s->arr];
  int e4 = 1[(s->arr)];
  int e5 = s->matrix[1][2];

  // GCC excludes pointers and vectors from scalar_storage_order. Arrays whose
  // ultimate element type is a pointer are likewise unaffected.
  int **pp = &s->p;
  int *pv = s->p;
  int **pa = &s->ptrs[0];
  v4i *vp = &s->v;

  // Nested records keep their own storage order.
  int *nested = &s->inner.i;

  (void)p1;
  (void)p2;
  (void)p3;
  (void)p4;
  (void)a1;
  (void)a2;
  (void)a3;
  (void)a4;
  (void)e1;
  (void)e2;
  (void)e3;
  (void)e4;
  (void)e5;
  (void)pp;
  (void)pv;
  (void)pa;
  (void)vp;
  (void)nested;
}

struct AnonymousFields {
  union __attribute__((scalar_storage_order("big-endian"))) {
    int i;
    int arr[2];
  };
};

void anonymous_field_rules(struct AnonymousFields *s) {
  int *p = &s->i; // expected-error {{cannot take address of scalar with reverse storage order}}
  int (*a1)[2] = &s->arr; // expected-warning {{address of array with reverse scalar storage order requested}}
  int *a2 = s->arr; // expected-warning {{address of array with reverse scalar storage order requested}}
  int element = s->arr[1];
  (void)p;
  (void)a1;
  (void)a2;
  (void)element;
}

struct __attribute__((scalar_storage_order("big-endian"))) OuterWithAnonymous {
  union {
    int i;
    int arr[2];
  };
};

void containing_order_does_not_cross_anonymous_record(
    struct OuterWithAnonymous *s) {
  int *p = &s->i;
  int *a = s->arr;
  (void)p;
  (void)a;
}

struct __attribute__((scalar_storage_order("invalid"))) S2 { // expected-warning {{'scalar_storage_order' attribute argument not supported: invalid}}
  int i;
};
