// RUN: %clang_cc1 -std=gnu89 -fnext-pointer-target-qualifier-compat -ast-dump %s | FileCheck %s --check-prefix=NEXT
// RUN: %clang_cc1 -std=gnu89 -ast-dump %s 2>&1 | FileCheck %s --check-prefix=DEFAULT

const int **si_c;
volatile int **si_v;
const int *si_direct_c;
volatile int *si_direct_v;
const unsigned int **ui_c;
volatile unsigned int **ui_v;
const unsigned int *ui_direct_c;
volatile unsigned int *ui_direct_v;
const long **sl_c;
volatile long **sl_v;
long **sl_plain;
const long **sl_const;
const unsigned long **ul_c;
volatile unsigned long **ul_v;
unsigned long **ul_plain;
const unsigned long **ul_const;
struct Record;
const struct Record **rec_c;
volatile struct Record **rec_v;
volatile struct Record **rec_v_reversed;
const struct Record **rec_c_reversed;
const struct Record *rec_direct_c;
volatile struct Record *rec_direct_v;
const void **void_c;
volatile void **void_v;
const void *void_direct_c;
volatile void *void_direct_v;
volatile void **void_v_reversed;
const void **void_c_reversed;
const int *const *nested_c;
volatile int *volatile *nested_v;
int *__restrict *restrict_c;
volatile int *__restrict *restrict_v;
int **unrestricted;
typedef const int *(*ret_c_fn)(void);
typedef volatile int *(*ret_v_fn)(void);
ret_c_fn ret_c;
ret_v_fn ret_v;
typedef int (*arg_c_fn)(const int *);
typedef int (*arg_v_fn)(volatile int *);
arg_c_fn arg_c;
arg_v_fn arg_v;
typedef const int (*scalar_return_c_fn)(void);
typedef volatile int (*scalar_return_v_fn)(void);
scalar_return_c_fn scalar_return_c;
scalar_return_v_fn scalar_return_v;
typedef void (*scalar_argument_c_fn)(const int);
typedef void (*scalar_argument_v_fn)(volatile int);
scalar_argument_c_fn scalar_argument_c;
scalar_argument_v_fn scalar_argument_v;

void probe(int c) {
  __typeof__(c ? si_c : si_v) signed_int;
  __typeof__(c ? si_v : si_c) signed_int_reversed;
  __typeof__(c ? si_direct_c : si_direct_v) signed_int_pointer;
  __typeof__(c ? si_direct_v : si_direct_c) signed_int_pointer_reversed;
  __typeof__(c ? ui_c : ui_v) unsigned_int;
  __typeof__(c ? ui_v : ui_c) unsigned_int_reversed;
  __typeof__(c ? ui_direct_c : ui_direct_v) unsigned_int_pointer;
  __typeof__(c ? ui_direct_v : ui_direct_c) unsigned_int_pointer_reversed;
  __typeof__(c ? sl_c : sl_v) signed_long;
  __typeof__(c ? sl_plain : sl_const) signed_long_special;
  __typeof__(c ? ul_c : ul_v) unsigned_long;
  __typeof__(c ? ul_plain : ul_const) unsigned_long_special;
  __typeof__(c ? rec_c : rec_v) record;
  __typeof__(c ? rec_v_reversed : rec_c_reversed) record_reversed;
  __typeof__(c ? rec_direct_c : rec_direct_v) record_pointer;
  __typeof__(c ? rec_direct_v : rec_direct_c) record_pointer_reversed;
  __typeof__(c ? void_c : void_v) void_type;
  __typeof__(c ? void_v_reversed : void_c_reversed) void_reversed;
  __typeof__(c ? void_direct_c : void_direct_v) void_pointer;
  __typeof__(c ? void_direct_v : void_direct_c) void_pointer_reversed;
  __typeof__(c ? nested_c : nested_v) nested;
  __typeof__(c ? restrict_c : restrict_v) restrict_nested;
  __typeof__(c ? restrict_c : unrestricted) restrict_mismatch;
  __typeof__(c ? ret_c : ret_v) return_function;
  __typeof__(c ? arg_c : arg_v) argument_function;
  __typeof__(c ? scalar_return_c : scalar_return_v) scalar_return_mismatch;
  __typeof__(c ? scalar_argument_c : scalar_argument_v) scalar_argument_mismatch;
}

// NEXT: signed_int 'typeof (c ? si_c : si_v)':'volatile int **'
// NEXT: signed_int_reversed 'typeof (c ? si_v : si_c)':'const int **'
// NEXT: signed_int_pointer 'typeof (c ? si_direct_c : si_direct_v)':'volatile int *'
// NEXT: signed_int_pointer_reversed 'typeof (c ? si_direct_v : si_direct_c)':'const int *'
// NEXT: unsigned_int 'typeof (c ? ui_c : ui_v)':'const unsigned int **'
// NEXT: unsigned_int_reversed 'typeof (c ? ui_v : ui_c)':'volatile unsigned int **'
// NEXT: unsigned_int_pointer 'typeof (c ? ui_direct_c : ui_direct_v)':'const unsigned int *'
// NEXT: unsigned_int_pointer_reversed 'typeof (c ? ui_direct_v : ui_direct_c)':'volatile unsigned int *'
// NEXT: signed_long 'typeof (c ? sl_c : sl_v)':'volatile long **'
// NEXT: signed_long_special 'typeof (c ? sl_plain : sl_const)':'long **'
// NEXT: unsigned_long 'typeof (c ? ul_c : ul_v)':'const unsigned long **'
// NEXT: unsigned_long_special 'typeof (c ? ul_plain : ul_const)':'unsigned long **'
// NEXT: record 'typeof (c ? rec_c : rec_v)':'const struct Record **'
// NEXT: record_reversed 'typeof (c ? rec_v_reversed : rec_c_reversed)':'volatile struct Record **'
// NEXT: record_pointer 'typeof (c ? rec_direct_c : rec_direct_v)':'const struct Record *'
// NEXT: record_pointer_reversed 'typeof (c ? rec_direct_v : rec_direct_c)':'volatile struct Record *'
// NEXT: void_type 'typeof (c ? void_c : void_v)':'const void **'
// NEXT: void_reversed 'typeof (c ? void_v_reversed : void_c_reversed)':'volatile void **'
// NEXT: void_pointer 'typeof (c ? void_direct_c : void_direct_v)':'const void *'
// NEXT: void_pointer_reversed 'typeof (c ? void_direct_v : void_direct_c)':'volatile void *'
// NEXT: nested 'typeof (c ? nested_c : nested_v)':'volatile int **'
// NEXT: restrict_nested 'typeof (c ? restrict_c : restrict_v)':'volatile int *__restrict *'
// NEXT: restrict_mismatch 'typeof (c ? restrict_c : unrestricted)':'void *'
// NEXT: return_function 'typeof (c ? ret_c : ret_v)':'volatile int *(*)(void)'
// NEXT: argument_function 'typeof (c ? arg_c : arg_v)':'int (*)(volatile int *)'
// NEXT: scalar_return_mismatch 'typeof (c ? scalar_return_c : scalar_return_v)':'void *'
// The parser canonicalizes top-level function parameter CV qualifiers away.
// NEXT: scalar_argument_mismatch 'typeof (c ? scalar_argument_c : scalar_argument_v)':'void (*)(int)'

// Without the opt-in, C keeps the existing incompatible-pointer fallback.
// DEFAULT: signed_int 'typeof (c ? si_c : si_v)':'void *'
// DEFAULT: signed_int_pointer 'typeof (c ? si_direct_c : si_direct_v)':'const volatile int *'
// DEFAULT: void_pointer 'typeof (c ? void_direct_c : void_direct_v)':'const volatile void *'
