// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
__thread int base_value = 11;
extern __thread int a_tls, b_tls, b_ie;
extern int *a_address(void), *a_distant(void), *b_address(void);
extern unsigned char *a_padding(void);
extern int a_local(void), a_other(void), a_switch(void), b_value(void);
extern int a_b_ie(void);
extern void migrate_back(void);
extern void copy_tail(void *, const void *);
typedef int i2 __attribute__((ext_vector_type(2)));
extern void compare(i2 *, i2 *);
static i2 vector_in = {2, -3};
static i2 vector_out;

int probe(void) {
  if (base_value != 11 || a_tls != 7 || b_tls != 19 || b_ie != 23)
    return 1;
  if (&a_tls != a_address() || &b_tls != b_address())
    return 2;
  // The test layout puts padding before distant. Both are in the same TLS
  // module and distant has a 64-byte alignment requirement.
  if (((unsigned)a_distant() & 63) ||
      (unsigned)a_distant() - (unsigned)a_padding() < 0x9000 ||
      *a_distant() != 0 || a_local() != 32 || a_other() != 42 || a_b_ie() != 19 || b_value() != 24)
    return 3;
  base_value = 51;
  a_tls = 31;
  b_tls = 41;
  b_ie = 43;
  *a_distant() = 17;
  if (a_other() != 84 || a_b_ie() != 41 || b_value() != 46 || a_switch() != 38)
    return 4;
  if (base_value != 11 || a_tls != 7 || b_tls != 19 || b_ie != 23 ||
      *a_distant() != 0 || a_local() != 32 || a_other() != 42)
    return 5;
  a_tls = 61;
  *a_distant() = 27;
  migrate_back();
  if (base_value != 51 || a_tls != 31 || b_tls != 41 || b_ie != 43 ||
      *a_distant() != 17 || a_other() != 84)
    return 6;

  unsigned char in[11] = {90, 1, 2, 3, 4, 5, 6, 7, 8, 9, 91};
  unsigned char out[11] = {92, 0, 0, 0, 0, 0, 0, 0, 0, 0, 93};
  copy_tail(out + 1, in + 1);
  for (unsigned i = 1; i < 10; ++i)
    if (out[i] != in[i])
      return 7;
  if (out[0] != 92 || out[10] != 93)
    return 8;
  compare(&vector_out, &vector_in);
  if (vector_out[0] != -1 || vector_out[1] != 0)
    return 9;
  return 0x600dcafe;
}
