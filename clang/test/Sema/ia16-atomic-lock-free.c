// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -fsyntax-only -DPRE486 %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80386 -fsyntax-only -DPRE486 %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80486 -fsyntax-only -DI486 %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu pentium -fsyntax-only -DI486 %s
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu pentium-mmx -fsyntax-only -DI486 %s

#ifdef PRE486
_Static_assert(!__atomic_always_lock_free(1, 0),
               "pre-486 byte atomics need a library fallback");
_Static_assert(!__atomic_always_lock_free(2, 0),
               "pre-486 word atomics need a library fallback");
_Static_assert(!__atomic_always_lock_free(4, 0),
               "32-bit atomics are not inline on IA-16");
#endif

#ifdef I486
_Static_assert(__atomic_always_lock_free(1, 0),
               "80486 and later provide byte atomics");
_Static_assert(__atomic_always_lock_free(2, 0),
               "80486 and later provide word atomics");
_Static_assert(!__atomic_always_lock_free(4, 0),
               "32-bit atomics are not inline on IA-16");
#endif
