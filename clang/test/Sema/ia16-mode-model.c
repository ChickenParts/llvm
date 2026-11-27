// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu i386 -mmemory-model=tiny -I %S/../../lib/Headers -std=c23 -fsyntax-only %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu i386 -mmemory-model=small -I %S/../../lib/Headers -std=c23 -fsyntax-only %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu i386 -mmemory-model=medium -I %S/../../lib/Headers -std=c23 -fsyntax-only %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu i386 -mmemory-model=compact -I %S/../../lib/Headers -std=c23 -fsyntax-only %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu i386 -mmemory-model=large -I %S/../../lib/Headers -std=c23 -fsyntax-only %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu i386 -mmemory-model=tiny -I %S/../../lib/Headers -std=c23 -DSUPPORTED -fsyntax-only %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu i386 -mmemory-model=small -I %S/../../lib/Headers -std=c23 -DSUPPORTED -fsyntax-only %s
// RUN: not %clang_cc1 -triple ia16-none-elf -target-cpu i386 -mmemory-model=medium -I %S/../../lib/Headers -std=c23 -DCALL -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=PUBLIC
// RUN: not %clang_cc1 -triple ia16-none-elf -target-cpu i386 -mmemory-model=compact -I %S/../../lib/Headers -std=c23 -DCALL -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=PUBLIC
// RUN: not %clang_cc1 -triple ia16-none-elf -target-cpu i386 -mmemory-model=large -I %S/../../lib/Headers -std=c23 -DCALL -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=PUBLIC
// RUN: not %clang_cc1 -triple ia16-none-elf -target-cpu i386 -mmemory-model=compact -I %S/../../lib/Headers -std=c23 -DDIRECT -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=DIRECT
// RUN: not %clang_cc1 -triple ia16-none-elf -target-cpu i386 -mmemory-model=large -I %S/../../lib/Headers -std=c23 -DDIRECT -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=DIRECT
// RUN: not %clang_cc1 -triple ia16-none-elf -target-cpu i386 -mmemory-model=medium -I %S/../../lib/Headers -std=c23 -DDIRECT -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=DIRECT
#include <ia16intrin.h>
unsigned short unrelated(void) { return __ia16_read_flags(); }
#ifdef SUPPORTED
void supported(ia16_descriptor_table_t *p) {
  __ia16_sgdt(p);
  __builtin_ia16_sgdt(p);
}
#endif
#ifdef CALL
void call_table(ia16_descriptor_table_t *p) { __ia16_sgdt(p); }
void call_transition(ia16_mode_segments_t s) { __ia16_enter_protected_mode(s); }
// PUBLIC: error: '__ia16_sgdt' is unavailable: requires the tiny or small memory model
// PUBLIC: error: '__ia16_enter_protected_mode' is unavailable: requires the tiny or small memory model
#endif
#ifdef DIRECT
void direct_table(void *p) { __builtin_ia16_sgdt(p); }
unsigned long direct_cr0(void) { return __builtin_ia16_read_cr0(); }
void direct_switch(void) { __builtin_ia16_mode_switch(8, 16, 16, 16, 1); }
// DIRECT: error: IA16 mode-control builtin requires the tiny or small memory model
// DIRECT: error: IA16 mode-control builtin requires the tiny or small memory model
// DIRECT: error: IA16 mode-control builtin requires the tiny or small memory model
#endif
