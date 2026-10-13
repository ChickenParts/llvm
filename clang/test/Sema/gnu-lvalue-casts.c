// RUN: %clang_cc1 -std=gnu89 -fgnu-lvalue-casts -verify %s
// RUN: %clang_cc1 -std=gnu89 -fgnu-lvalue-casts -verify -ast-dump %s | FileCheck %s --check-prefix=AST

struct HasConstField {
  const int member : 1; // expected-note 2 {{declared const here}}
};

struct BitFields {
  unsigned int before : 3;
  unsigned int value : 5;
  unsigned int after : 4;
};

void valid_cast_assignments(signed char *small, unsigned char *byte,
                            int **pointer) {
  (int)*small = 300;
  (const int)*small = 23;
  ((unsigned int)(short)*small) = 0x10001u;
  (unsigned char)*byte |= 0x100u;
  (unsigned char *)*pointer += 3;
  ++(int)*small;
  ((int)*small)++;
}

void valid_cast_bitfield_assignments(struct BitFields *bits) {
  (unsigned int)bits->value = 35;
  (unsigned char)bits->value += 3;
  (void)(unsigned int)bits->value++;
  ++(unsigned int)bits->value;
}

void valid_address_casts(int *object, const int *read_only) {
  long *wide_address = &(long)*object;
  int *cast_away_const = &(int)*read_only;
  (void)wide_address;
  (void)cast_away_const;
}

int get_value(void);

void invalid_cast_assignments(int *object, const int *read_only,
                              struct HasConstField *aggregate, int value) {
  (int)*read_only = value; // expected-error {{read-only variable is not assignable}}
  (int)aggregate->member = value; // expected-error {{cannot assign to non-static data member 'member' with const-qualified type 'const int'}}
  *aggregate = *aggregate; // expected-error {{cannot assign to lvalue with const-qualified data member 'member'}}
  (int)7 = value; // expected-error {{not assignable}}
  (int)get_value() = value; // expected-error {{not assignable}}
  ++(int)*read_only; // expected-error {{read-only variable is not assignable}}
}

void invalid_void_casts(int *object, int value) {
  (void)*object = value; // expected-error {{expression is not assignable}}
  ++(void)*object; // expected-error {{cannot increment value of type 'void'}}
  &(void)*object; // expected-error {{cannot take the address of an rvalue of type 'void'}}
}

void invalid_address_casts(int value, struct HasConstField *aggregate,
                           struct BitFields *bits) {
  (void)&(int)value; // valid: cast operand is an object lvalue
  (void)&(int)7; // expected-error {{cannot take the address of an rvalue of type 'int'}}
  (void)&(long)aggregate->member; // expected-error {{address of bit-field}}
  (void)&(long)bits->value; // expected-error {{address of bit-field}}
}

// AST: PseudoObjectExpr
// AST: OpaqueValueExpr
// AST: CompoundAssignOperator
