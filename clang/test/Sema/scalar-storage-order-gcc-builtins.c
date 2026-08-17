// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=c11 -fsyntax-only -verify %s
// RUN: %clang_cc1 -triple powerpc64-unknown-linux-gnu -std=c11 -fsyntax-only -verify %s
// expected-no-diagnostics

#if __BYTE_ORDER__ == __ORDER_LITTLE_ENDIAN__
#define REVERSE_ORDER __attribute__((scalar_storage_order("big-endian")))
#else
#define REVERSE_ORDER __attribute__((scalar_storage_order("little-endian")))
#endif

typedef __SIZE_TYPE__ size_t;
void *malloc(size_t) __attribute__((malloc));
void *memset(void *, int, size_t);
void *memcpy(void *__restrict, const void *__restrict, size_t);
int memcmp(const void *, const void *, size_t);

struct scalar_record {
  unsigned int value;
} REVERSE_ORDER;

typedef struct scalar_record scalar_record;

struct byte_record {
  unsigned char value;
} REVERSE_ORDER;

typedef struct byte_record byte_record;

struct record_pair {
  scalar_record scalars[1];
  byte_record bytes[1];
} REVERSE_ORDER;

typedef struct record_pair record_pair;

union record_union {
  scalar_record scalars[1];
  byte_record bytes[1];
} REVERSE_ORDER;

typedef union record_union record_union;

void exercise_representation_builtins(void) {
  record_pair *first = __builtin_alloca(sizeof(record_pair));
  record_union *second = __builtin_alloca(sizeof(record_union));

  first = malloc(sizeof(record_pair));
  second = malloc(sizeof(record_union));

  memset(first, 0, sizeof(record_pair));
  memcpy(second, first, sizeof(record_union));
  (void)memcmp(first, second, sizeof(record_union));
}
