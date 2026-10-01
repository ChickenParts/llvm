// RUN: %clang -target m68k-next-nextstep -fsyntax-only %s
// RUN: %clang -target m68k-next-nextstep -x c++ -fsyntax-only %s
// RUN: not %clang -target m68k-unknown-unknown-macho -fsyntax-only %s 2>&1 \
// RUN:   | FileCheck %s --check-prefix=GENERIC-ERROR
// RUN: %clang -target m68k-unknown-unknown-macho -x c++ -fsyntax-only %s
// RUN: %clang -### -target m68k-next-nextstep -fsyntax-only %s 2>&1 \
// RUN:   | FileCheck %s --check-prefix=NEXTSTEP
// RUN: %clang -### -target m68k-unknown-unknown-macho -fsyntax-only %s 2>&1 \
// RUN:   | FileCheck %s --check-prefix=GENERIC

// NEXTSTEP: "-cc1"
// NEXTSTEP-SAME: "-fno-builtin-va_end"
// GENERIC: "-cc1"
// GENERIC-NOT: "-fno-builtin-va_end"
// GENERIC-ERROR: error: cannot redeclare builtin function 'va_end'

void va_end(char *);

void use_explicit_builtin_va_end(__builtin_va_list ap) {
  __builtin_va_end(ap);
}
