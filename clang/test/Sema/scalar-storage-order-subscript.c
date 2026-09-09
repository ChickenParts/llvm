// RUN: %clang_cc1 -fsyntax-only -Wscalar-storage-order -verify %s

struct __attribute__((scalar_storage_order("big-endian"))) S {
  int values[4];
  int matrix[2][2];
};

#define INDEX(A, I) ((A)[(I)])
#define REVERSE_INDEX(I, A) ((I)[(A)])
#define PAREN_ARRAY(A) (A)

int read_subscripts(struct S *s) {
  int a = s->values[0];
  int b = (s->values)[1];
  int c = 2[s->values];
  int d = 3[(s->values)];
  int e = s->matrix[1][0];
  int f = INDEX(s->values, 1);
  int g = REVERSE_INDEX(2, s->values);
  int h = INDEX(PAREN_ARRAY(s->values), 3);
  return a + b + c + d + e + f + g + h;
}

void consume(int *);

int *return_decay(struct S *s) {
  return s->values; // expected-warning {{address of array with reverse scalar storage order requested}}
}

void call_decay(struct S *s) {
  consume(s->values); // expected-warning {{address of array with reverse scalar storage order requested}}
  consume((s->values)); // expected-warning {{address of array with reverse scalar storage order requested}}
  consume(PAREN_ARRAY(s->values)); // expected-warning {{address of array with reverse scalar storage order requested}}
}

int *explicit_address(struct S *s) {
  return &s->values[0]; // expected-error {{cannot take address of scalar with reverse storage order}}
}
