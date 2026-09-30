// RUN: %clang_cc1 -triple m68k-next-nextstep -target-cpu M68040 -std=c11 -dM -E %s | FileCheck %s --check-prefix=NEXTSTEP
// RUN: %clang_cc1 -triple m68k-next-nextstep -target-cpu M68040 -std=c11 -fsyntax-only %s
// RUN: %clang --target=m68k-next-nextstep -dM -E %s | FileCheck %s --check-prefix=NO-BLOCKS --implicit-check-not=__BLOCKS__

// NO-BLOCKS: #define __NeXT__ 1

// NEXTSTEP-DAG: #define __MACH__ 1
// NEXTSTEP-DAG: #define __NeXT__ 1
// NEXTSTEP-DAG: #define __unix__ 1
// NEXTSTEP-DAG: #define mc68000 1
// NEXTSTEP-DAG: #define NeXT 1
// NEXTSTEP-DAG: #define unix 1

#include <stddef.h>

typedef char size_t_is_unsigned_long[
    __builtin_types_compatible_p(size_t, unsigned long) ? 1 : -1];
typedef char ptrdiff_t_is_long[
    __builtin_types_compatible_p(ptrdiff_t, long) ? 1 : -1];
typedef char wchar_t_is_unsigned_short[
    __builtin_types_compatible_p(wchar_t, unsigned short) ? 1 : -1];
