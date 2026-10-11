// RUN: %clang --target=m68k-next-nextstep -pg -O0 -S %s -o - | FileCheck %s --check-prefix=PG-O0
// RUN: %clang --target=m68k-next-nextstep -pg -O1 -S %s -o - | FileCheck %s --check-prefix=PG-O1
// RUN: %clang --target=m68k-unknown-linux-gnu -pg -O0 -S %s -o - | FileCheck %s --check-prefix=ELF-PG
// RUN: not %clang --target=m68k-next-nextstep -pg -O1 -fomit-frame-pointer -S %s -o - 2>&1 | FileCheck %s --check-prefix=PG-FRAME-POINTER

__attribute__((noinline)) int profiled(int value) { return value + 1; }

__attribute__((noinline, no_instrument_function)) int
excluded_from_profiling(int value) {
  return value + 2;
}

__attribute__((noinline)) int call_profiled(int value) {
  return profiled(value) + excluded_from_profiling(value);
}

// PG-O0-LABEL: _profiled:
// PG-O0: link.w %a6
// PG-O0: jsr mcount
// PG-O0-NOT: jsr _mcount
// PG-O0-LABEL: _excluded_from_profiling:
// PG-O0: link.w %a6
// PG-O0-NOT: jsr mcount
// PG-O0-NOT: jsr _mcount
// PG-O0-LABEL: _call_profiled:
// PG-O0: link.w %a6
// PG-O0: jsr mcount
// PG-O0-NOT: jsr _mcount

// PG-O1-LABEL: _profiled:
// PG-O1: link.w %a6
// PG-O1: jsr mcount
// PG-O1-NOT: jsr _mcount
// PG-O1-LABEL: _excluded_from_profiling:
// PG-O1: link.w %a6
// PG-O1-NOT: jsr mcount
// PG-O1-NOT: jsr _mcount
// PG-O1-LABEL: _call_profiled:
// PG-O1: link.w %a6
// PG-O1: jsr mcount
// PG-O1-NOT: jsr _mcount

// ELF-PG-LABEL: profiled:
// ELF-PG: link.w %a6
// ELF-PG: jsr (mcount@PLT,%pc)

// PG-FRAME-POINTER: error: invalid argument '-fomit-frame-pointer' not allowed with '-pg'
