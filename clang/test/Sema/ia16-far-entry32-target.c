// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=small -std=c23 \
// RUN:   -Werror=unknown-attributes -fsyntax-only -verify=cpu %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu i386 -mmemory-model=medium -std=c23 \
// RUN:   -Werror=unknown-attributes -fsyntax-only -verify=model %s

#include <ia16intrin.h>

extern unsigned char __stack_top[] __attribute__((aligned(2)));

[[clang::ia16_far_entry32(__stack_top)]]
void entry(ia16_far_entry32_state_ptr_t state);
// cpu-error@-1 {{requires an effective 80386 or later target}}
// model-error@-2 {{requires the tiny or small memory model}}
