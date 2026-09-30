// RUN: %clang_cc1 -triple m68k-apple-nextstep3.1 -std=gnu17 -E -dM -x c /dev/null | FileCheck %s --check-prefix=NEXT-GNU
// RUN: %clang_cc1 -triple m68k-apple-nextstep3.1 -std=c17 -E -dM -x c /dev/null | FileCheck %s --check-prefix=NEXT-STRICT --implicit-check-not='#define _NEXT_SOURCE'
// RUN: %clang_cc1 -triple x86_64-apple-darwin -std=gnu17 -E -dM -x c /dev/null | FileCheck %s --check-prefix=OTHER --implicit-check-not='#define __ARCHITECTURE__' --implicit-check-not='#define m68k' --implicit-check-not='#define _NEXT_SOURCE'

// NEXT-GNU-DAG: #define __ARCHITECTURE__ "m68k"
// NEXT-GNU-DAG: #define _NEXT_SOURCE 1
// NEXT-GNU-DAG: #define m68k 1
// NEXT-STRICT-DAG: #define __ARCHITECTURE__ "m68k"
// NEXT-STRICT-DAG: #define m68k 1
// OTHER: #define __MACH__ 1
