// RUN: %clang_cc1 -fsyntax-only -verify=disabled -I %S/Inputs/gnu-import-reinclude/include-next/first -I %S/Inputs/gnu-import-reinclude/include-next/second %s
// RUN: %clang_cc1 -fsyntax-only -fgnu-import-reinclude -verify=enabled -I %S/Inputs/gnu-import-reinclude/include-next/first -I %S/Inputs/gnu-import-reinclude/include-next/second %s
// enabled-no-diagnostics

#include <entry.h>

#ifndef INCLUDE_NEXT_REENTERED
// disabled-error@+1 {{#include_next did not re-enter the previously imported header}}
#error "#include_next did not re-enter the previously imported header"
#endif
