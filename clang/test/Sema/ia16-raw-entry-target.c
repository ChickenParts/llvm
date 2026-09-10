// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=medium \
// RUN:   -std=c23 -fsyntax-only -verify=medium %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 80386 -mmemory-model=small \
// RUN:   -std=c23 -fsyntax-only -verify=cpu %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=small \
// RUN:   -std=c23 -fsyntax-only -verify=override %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -mmemory-model=small \
// RUN:   -std=c23 -fsyntax-only -verify=default %s

#include <ia16intrin.h>

extern unsigned char __stack_end[] __attribute__((aligned(2)));
extern unsigned char __entry_snapshot_scratch[28] __attribute__((aligned(2)));
typedef ia16_context_t snapshot_t;

[[noreturn]] [[clang::ia16_raw_entry(__stack_end, 1, 1, 1, 1, 1, // medium-error {{requires the tiny or small memory model}}
                                      __entry_snapshot_scratch)]]
void medium_model(snapshot_t incoming); // cpu-error {{requires an 8086 target}}

[[noreturn]] [[clang::ia16_raw_entry(__stack_end, 1, 1, 1, 1, 1, // medium-error {{requires the tiny or small memory model}}
                                      __entry_snapshot_scratch)]]
void newer_cpu(snapshot_t incoming); // cpu-error {{requires an 8086 target}}

__attribute__((target("arch=80386")))
[[noreturn]] [[clang::ia16_raw_entry(__stack_end, 1, 1, 1, 1, 1, // medium-error {{requires the tiny or small memory model}}
                                      __entry_snapshot_scratch)]]
void overridden_cpu(snapshot_t incoming); // cpu-error {{requires an 8086 target}}
// override-error@-1 {{requires an 8086 target}}
// default-error@-2 {{requires an 8086 target}}
