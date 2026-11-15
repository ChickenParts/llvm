// REQUIRES: x86-registered-target
// RUN: not %clang_cc1 -triple ia16-unknown-elf -mmemory-model=huge -fsyntax-only %s \
// RUN:   2>&1 | FileCheck --check-prefix=INVALID-HUGE %s
// RUN: not %clang_cc1 -triple ia16-unknown-elf -mmemory-model=bogus -emit-llvm %s -o - \
// RUN:   2>&1 | FileCheck --check-prefix=INVALID-BOGUS %s
// RUN: %clang_cc1 -triple ia16-unknown-elf -mmemory-model=bogus -mmemory-model=large \
// RUN:   -fsyntax-only %s
// RUN: not %clang_cc1 -triple ia16-unknown-elf -mmemory-model=small -mmemory-model=bogus \
// RUN:   -fsyntax-only %s 2>&1 | FileCheck --check-prefix=INVALID-BOGUS %s

int ia16_memory_model_cc1(void) { return 0; }

// INVALID-HUGE: error: invalid value 'huge' in '-mmemory-model=huge', expected one of: tiny, small, medium, compact, large
// INVALID-BOGUS: error: invalid value 'bogus' in '-mmemory-model=bogus', expected one of: tiny, small, medium, compact, large
