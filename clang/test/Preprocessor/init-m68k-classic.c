// RUN: %clang_cc1 -E -dM -triple m68k-apple-classic -target-cpu M68000 \
// RUN:   < /dev/null | FileCheck -match-full-lines --check-prefix=CLASSIC \
// RUN:   --implicit-check-not=__MACH__ %s
// RUN: %clang_cc1 -E -dM -triple m68k-unknown-elf -target-cpu M68000 \
// RUN:   < /dev/null | FileCheck -match-full-lines --check-prefix=ELF \
// RUN:   --implicit-check-not=__MAC_OS_CLASSIC__ \
// RUN:   --implicit-check-not=__MACOS__ \
// RUN:   --implicit-check-not=macintosh %s

// CLASSIC-DAG: #define __APPLE__ 1
// CLASSIC-DAG: #define __MACOS__ 1
// CLASSIC-DAG: #define __MAC_OS_CLASSIC__ 1
// CLASSIC-DAG: #define __m68k__ 1
// CLASSIC-DAG: #define macintosh 1

// ELF: #define __m68k__ 1
