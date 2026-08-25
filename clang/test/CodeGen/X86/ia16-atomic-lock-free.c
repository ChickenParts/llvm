// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 \
// RUN:   -DEXPECT_NARROW_LOCK_FREE=0 -fsyntax-only %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu v20 \
// RUN:   -DEXPECT_NARROW_LOCK_FREE=0 -fsyntax-only %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu v30 \
// RUN:   -DEXPECT_NARROW_LOCK_FREE=0 -fsyntax-only %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80186 \
// RUN:   -DEXPECT_NARROW_LOCK_FREE=0 -fsyntax-only %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80286 \
// RUN:   -DEXPECT_NARROW_LOCK_FREE=0 -fsyntax-only %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80386 \
// RUN:   -DEXPECT_NARROW_LOCK_FREE=0 -fsyntax-only %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80486 \
// RUN:   -DEXPECT_NARROW_LOCK_FREE=1 -fsyntax-only %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu pentium-mmx \
// RUN:   -DEXPECT_NARROW_LOCK_FREE=1 -fsyntax-only %s

#if EXPECT_NARROW_LOCK_FREE
_Static_assert(__atomic_always_lock_free(1, 0),
               "byte atomics must be lock-free");
_Static_assert(__atomic_always_lock_free(2, 0),
               "word atomics must be lock-free");
#else
_Static_assert(!__atomic_always_lock_free(1, 0),
               "byte atomics must use a library fallback");
_Static_assert(!__atomic_always_lock_free(2, 0),
               "word atomics must use a library fallback");
#endif

_Static_assert(!__atomic_always_lock_free(4, 0),
               "IA-16 must not claim native 32-bit atomics");
_Static_assert(!__atomic_always_lock_free(8, 0),
               "IA-16 must not claim native 64-bit atomics");
