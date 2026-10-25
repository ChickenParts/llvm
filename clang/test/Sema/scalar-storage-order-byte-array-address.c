// RUN: %clang_cc1 -fsyntax-only -Wscalar-storage-order -verify %s

typedef unsigned char uint8_t;
typedef uint8_t uuid_octet;

struct __attribute__((scalar_storage_order("big-endian"))) Wire {
  char chars[4];
  signed char signed_chars[4];
  unsigned char unsigned_chars[4];
  uuid_octet uuid[2][8];
  unsigned short words[4];
  unsigned int dwords[2];
  unsigned char byte_scalar;
  unsigned short word_scalar;
};

void consume(const void *);

void consume_byte_arrays(struct Wire *w) {
  consume(w->chars);
  consume(&w->chars);
  consume(&w->chars[0]);

  consume(w->signed_chars);
  consume(&w->signed_chars);
  consume(&w->signed_chars[0]);

  consume(w->unsigned_chars);
  consume(&w->unsigned_chars);
  consume(&w->unsigned_chars[0]);

  consume(w->uuid);
  consume(&w->uuid);
  consume(&w->uuid[0]);
  consume(&w->uuid[0][0]);
}

void preserve_wide_scalar_diagnostics(struct Wire *w) {
  consume(w->words); // expected-warning {{address of array with reverse scalar storage order requested}}
  consume(&w->words); // expected-warning {{address of array with reverse scalar storage order requested}}
  consume(&w->words[0]); // expected-error {{cannot take address of scalar with reverse storage order}}

  consume(w->dwords); // expected-warning {{address of array with reverse scalar storage order requested}}
  consume(&w->dwords); // expected-warning {{address of array with reverse scalar storage order requested}}
  consume(&w->dwords[0]); // expected-error {{cannot take address of scalar with reverse storage order}}
}

void preserve_scalar_field_address_restrictions(struct Wire *w) {
  consume(&w->byte_scalar); // expected-error {{cannot take address of scalar with reverse storage order}}
  consume(&w->word_scalar); // expected-error {{cannot take address of scalar with reverse storage order}}
}

unsigned short read_typed_scalar(struct Wire *w) { return w->words[0]; }
