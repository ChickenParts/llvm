// RUN: %clang_cc1 -E -dM -triple m68k-apple-classic -target-cpu M68000 \
// RUN:   < /dev/null | FileCheck -match-full-lines \
// RUN:   --check-prefixes=COMMON,CLASSIC --implicit-check-not=__MACH__ %s
// RUN: %clang_cc1 -E -dM -triple m68k-unknown-elf -target-cpu M68000 \
// RUN:   < /dev/null | FileCheck -match-full-lines \
// RUN:   --check-prefixes=COMMON,ELF \
// RUN:   --implicit-check-not=__MAC_OS_CLASSIC__ \
// RUN:   --implicit-check-not=__MACOS__ \
// RUN:   --implicit-check-not=macintosh %s

// COMMON-DAG: #define __BIGGEST_ALIGNMENT__ 2
// COMMON-DAG: #define __SIZEOF_DOUBLE__ 8
// COMMON-DAG: #define __SIZEOF_FLOAT__ 4
// COMMON-DAG: #define __SIZEOF_INT__ 4
// COMMON-DAG: #define __SIZEOF_LONG_DOUBLE__ 8
// COMMON-DAG: #define __SIZEOF_LONG_LONG__ 8
// COMMON-DAG: #define __SIZEOF_LONG__ 4
// COMMON-DAG: #define __SIZEOF_POINTER__ 4
// COMMON-DAG: #define __SIZEOF_SHORT__ 2

// CLASSIC-DAG: #define __APPLE__ 1
// CLASSIC-DAG: #define __MACOS__ 1
// CLASSIC-DAG: #define __MAC_OS_CLASSIC__ 1
// CLASSIC-DAG: #define __m68k__ 1
// CLASSIC-DAG: #define macintosh 1

// ELF: #define __m68k__ 1
