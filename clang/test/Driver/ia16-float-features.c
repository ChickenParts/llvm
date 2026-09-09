// RUN: %clang -target ia16-none-elf -march=80386 -msoft-float -Werror -### -c %s 2>&1 | FileCheck %s --check-prefix=SOFT
// RUN: %clang -target ia16-none-elf -march=80386 -msoft-float -mno-soft-float -Werror -### -c %s 2>&1 | FileCheck %s --check-prefix=HARD
// SOFT: "-target-feature" "+soft-float"
// SOFT: "-no-implicit-float"
// HARD: "-target-feature" "-soft-float"
// HARD-NOT: "-no-implicit-float"
double add(double x, double y) { return x + y; }
