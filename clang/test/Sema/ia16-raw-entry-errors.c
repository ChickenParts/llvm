// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=small -std=c23 \
// RUN:   -fsyntax-only -verify %s

#include <ia16intrin.h>

extern unsigned char __stack_end[] __attribute__((aligned(2)));
extern unsigned char __unaligned_stack_end[];
extern unsigned long __wide_stack_end;
extern unsigned char __entry_snapshot_scratch[28] __attribute__((aligned(2)));
extern unsigned char __small_scratch[4] __attribute__((aligned(2)));
extern unsigned char __unaligned_scratch[28];
extern unsigned char __incomplete_scratch[];
extern const unsigned char __const_scratch[28] __attribute__((aligned(2)));
typedef unsigned char scratch_array_t[28];
extern const scratch_array_t __const_typedef_scratch __attribute__((aligned(2)));

typedef ia16_context_t snapshot_t;

#define RAW_ARGS __stack_end, 1, 1, 1, 1, 1, __entry_snapshot_scratch

[[noreturn]] [[clang::ia16_raw_entry(RAW_ARGS)]]
void good(snapshot_t incoming);

[[clang::ia16_raw_entry(RAW_ARGS)]]
[[noreturn]] void redeclared(snapshot_t incoming);
[[noreturn]] [[clang::ia16_raw_entry(RAW_ARGS)]]
void redeclared(snapshot_t incoming) {
  (void)incoming;
  for (;;) {
  }
}

[[clang::ia16_raw_entry(RAW_ARGS)]]
void missing_noreturn(snapshot_t incoming); // expected-error {{requires a void, noreturn function}}

[[clang::ia16_raw_entry(__stack_end, 1, 1, 1, 1, 0)]]
void compact_missing_noreturn(void); // expected-error {{without snapshot capture requires a void, noreturn function with no parameters}}

[[noreturn]] [[clang::ia16_raw_entry(RAW_ARGS)]]
int nonvoid(snapshot_t incoming); // expected-error@-1 {{requires a void, noreturn function}}

[[noreturn]] [[clang::ia16_raw_entry(RAW_ARGS)]]
void wrong_snapshot(unsigned short incoming); // expected-error@-1 {{requires a void, noreturn function}}

[[noreturn]] [[clang::ia16_raw_entry(__stack_end, 1, 1, 1, 1, 1)]]
void missing_scratch(snapshot_t incoming); // expected-error@-1 {{requires a snapshot scratch declaration}}

[[noreturn]] [[clang::ia16_raw_entry(__stack_end, 1, 1, 1, 1, 0,
                                      __entry_snapshot_scratch)]]
void no_snapshot(snapshot_t incoming); // expected-error@-2 {{without snapshot capture requires a void, noreturn function with no parameters}}

[[noreturn]] [[clang::ia16_raw_entry(__stack_end, 1, 1, 1, 0, 0)]]
void compact_with_argument(unsigned short incoming); // expected-error@-1 {{without snapshot capture requires a void, noreturn function with no parameters}}

[[noreturn]] [[clang::ia16_raw_entry(__stack_end, 1, 1, 1, 0, 0,
                                      __entry_snapshot_scratch)]]
void compact_with_scratch(void); // expected-error@-1 {{snapshot scratch must be absent when snapshot capture is disabled}}

[[noreturn]] [[clang::ia16_raw_entry(__wide_stack_end, 1, 1, 1, 1, 1,
                                      __entry_snapshot_scratch)]]
void wide_stack_end(snapshot_t incoming); // expected-error@-2 {{linker declaration must describe an 8-bit object or a 16-bit word address}}

[[noreturn]] [[clang::ia16_raw_entry(__unaligned_stack_end, 1, 1, 1, 1, 1,
                                      __entry_snapshot_scratch)]]
void unaligned_stack_end(snapshot_t incoming); // expected-error@-2 {{stack-end linker declaration must be two-byte aligned}}

[[noreturn]] [[clang::ia16_raw_entry((unsigned char *)__stack_end, 1, 1, 1, 1, 1,
                                      __entry_snapshot_scratch)]]
void cast_stack(snapshot_t incoming); // expected-error@-2 {{stack-end operand must name an external linker declaration}}

[[noreturn]] [[clang::ia16_raw_entry(__stack_end, 3, 1, 1, 1, 1,
                                      __entry_snapshot_scratch)]]
void bad_segment(snapshot_t incoming); // expected-error@-2 {{stack segment operand must be a CS/zero constant}}

[[noreturn]] [[clang::ia16_raw_entry(__stack_end, 1, 1, 2, 1, 1,
                                      __entry_snapshot_scratch)]]
void bad_policy(snapshot_t incoming); // expected-error@-2 {{direction policy must be an integer constant in the range 0..1}}

[[noreturn]] [[clang::ia16_raw_entry(__stack_end, 1, 1, 1, 1, 1,
                                      __small_scratch)]]
void small_scratch(snapshot_t incoming); // expected-error@-1 {{snapshot scratch must be an external, two-byte-aligned declaration of at least 28 bytes}}

[[noreturn]] [[clang::ia16_raw_entry(__stack_end, 1, 1, 1, 1, 1,
                                      __unaligned_scratch)]]
void unaligned_scratch(snapshot_t incoming); // expected-error@-1 {{snapshot scratch must be an external, two-byte-aligned declaration of at least 28 bytes}}

[[noreturn]] [[clang::ia16_raw_entry(__stack_end, 1, 1, 1, 1, 1,
                                      __incomplete_scratch)]]
void incomplete_scratch(snapshot_t incoming); // expected-error@-1 {{snapshot scratch must be an external, two-byte-aligned declaration of at least 28 bytes}}

[[noreturn]] [[clang::ia16_raw_entry(__stack_end, 1, 1, 1, 1, 1,
                                      __const_scratch)]]
void const_scratch(snapshot_t incoming); // expected-error@-1 {{snapshot scratch must be an external, two-byte-aligned declaration of at least 28 bytes}}

[[noreturn]] [[clang::ia16_raw_entry(__stack_end, 1, 1, 1, 1, 1,
                                      __const_typedef_scratch)]]
void const_typedef_scratch(snapshot_t incoming); // expected-error@-1 {{snapshot scratch must be an external, two-byte-aligned declaration of at least 28 bytes}}

void ordinary_caller(snapshot_t incoming) {
  good(incoming); // expected-error {{IA16 foreign entry function cannot be called as an ordinary C function}}
}

// The raw identity is part of the function type, so it follows a function
// pointer and rejects an indirect call as well.
typedef __typeof__(&good) raw_entry_pointer_t;
void indirect_caller(snapshot_t incoming) {
  raw_entry_pointer_t entry = good;
  entry(incoming); // expected-error {{IA16 foreign entry function cannot be called as an ordinary C function}}
}

typedef void (*ordinary_entry_pointer_t)(snapshot_t);
void cast_indirect_caller(snapshot_t incoming) {
  ordinary_entry_pointer_t entry =
      (ordinary_entry_pointer_t)&good; // expected-error {{IA16 foreign entry function cannot be called as an ordinary C function}}
  (void)entry;
  (void)incoming;
}

[[noreturn]] [[clang::ia16_raw_entry(RAW_ARGS)]]
void has_return(snapshot_t incoming) {
  (void)incoming;
  return; // expected-error {{raw entry function cannot contain a return statement}}
}
