// RUN: %clang_cc1 -triple x86_64 -std=gnu23 -fsyntax-only -verify %s
// RUN: %clang_cc1 -triple powerpc64 -std=gnu23 -fsyntax-only -verify %s

#if __BYTE_ORDER__ == __ORDER_LITTLE_ENDIAN__
#define REVERSE __attribute__((scalar_storage_order("big-endian")))
#else
#define REVERSE __attribute__((scalar_storage_order("little-endian")))
#endif
struct REVERSE journal_header {
  unsigned magic;
};
void release(void *) __attribute__((ownership_takes(malloc, 1)));
void release(void *);
void sink(void *);
void consume_two(void *, void *) __attribute__((ownership_takes(malloc, 2)));
void hold(void *) __attribute__((ownership_holds(malloc, 1)));
void custom(void *) __attribute__((ownership_takes(other, 1)));
#define RELEASE(p) release(p)
void exercise(struct journal_header *p) {
  release(p);
  RELEASE(p);
  consume_two(p, p); // expected-warning {{incompatible scalar storage order}}
  sink(p);           // expected-warning {{incompatible scalar storage order}}
  hold(p);           // expected-warning {{incompatible scalar storage order}}
  custom(p);         // expected-warning {{incompatible scalar storage order}}
  void (*indirect)(void *) = release;
  indirect(p); // expected-warning {{incompatible scalar storage order}}
}
