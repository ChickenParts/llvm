// Check that the GCC-compatible -malign-int/-mno-align-int spellings and the
// generic -mabi= all reach cc1 as -target-abi, and that the last one on the
// command line wins when they are mixed.

// RUN: %clang -### --target=m68k-linux-gnu -c %s 2>&1 | FileCheck %s --check-prefix=DEFAULT
// DEFAULT-NOT: "-target-abi"

// RUN: %clang -### --target=m68k-linux-gnu -malign-int -c %s 2>&1 \
// RUN:   | FileCheck %s --check-prefix=ALIGNINT
// ALIGNINT: "-target-abi" "align-int"

// RUN: %clang -### --target=m68k-linux-gnu -mno-align-int -c %s 2>&1 \
// RUN:   | FileCheck %s --check-prefix=GNU
// GNU: "-target-abi" "gnu"

// RUN: %clang -### --target=m68k-linux-gnu -mabi=align-int -c %s 2>&1 \
// RUN:   | FileCheck %s --check-prefix=ALIGNINT

// Last one wins, in both directions.
// RUN: %clang -### --target=m68k-linux-gnu -malign-int -mno-align-int -c %s 2>&1 \
// RUN:   | FileCheck %s --check-prefix=GNU
// RUN: %clang -### --target=m68k-linux-gnu -mno-align-int -malign-int -c %s 2>&1 \
// RUN:   | FileCheck %s --check-prefix=ALIGNINT

// An unknown ABI is rejected rather than silently ignored.
// RUN: not %clang -c --target=m68k-linux-gnu -mabi=bogus %s 2>&1 \
// RUN:   | FileCheck %s --check-prefix=BAD
// BAD: error: unknown target ABI 'bogus'
