// RUN: %clang_cc1 -std=c++20 -fsyntax-only -Wunknown-pragmas -verify %s

#pragma scalar_storage_order big-endian // expected-warning {{unknown pragma ignored}}
struct CanonicalPragma {
  int value;
};

#pragma GCC scalar_storage_order big-endian // expected-warning {{unknown pragma ignored}}
struct CompatibilityPragma {
  int value;
};

// scalar_storage_order is a C-only extension. In particular, an ignored C++
// pragma must not leak an implicit attribute onto subsequent records.
void address_rules(CanonicalPragma *canonical,
                   CompatibilityPragma *compatibility) {
  int *p1 = &canonical->value;
  int *p2 = &compatibility->value;
  (void)p1;
  (void)p2;
}
