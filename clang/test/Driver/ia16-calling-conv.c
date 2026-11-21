// RUN: %clang -### --target=ia16-pc-msdos -fdefault-calling-conv=watcall -c %s -o %t.o 2>&1 | FileCheck %s --check-prefix=WATCALL
// RUN: %clang -### --target=ia16-pc-msdos -mrtd -c %s -o %t.o 2>&1 | FileCheck %s --check-prefix=MRTD
// RUN: not %clang --target=ia16-pc-msdos -mregparm=3 -c %s -o %t.o 2>&1 | FileCheck %s --check-prefix=REGPARM

int value;

// WATCALL: "-fdefault-calling-conv=watcall"
// MRTD: "-fdefault-calling-conv=stdcall"
// REGPARM: error: unsupported option '-mregparm' for target 'ia16-pc-msdos'
