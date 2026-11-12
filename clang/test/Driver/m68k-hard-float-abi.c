// RUN: %clang --target=m68k-linux-gnu -mcpu=M68040 -mhard-float -### -c %s 2>&1 | FileCheck %s --check-prefix=HARD
// RUN: %clang --target=m68k-linux-gnu -mcpu=M68040 -mhard-float -msoft-float -### -c %s 2>&1 | FileCheck %s --check-prefix=SOFT
// RUN: %clang --target=m68k-next-nextstep -mcpu=M68040 -mhard-float -### -c %s 2>&1 | FileCheck %s --check-prefix=NEXT
// HARD: "-target-feature" "+native-fpu"
// HARD: "-target-feature" "+hard-float-abi"
// SOFT-NOT: "+hard-float-abi"
// SOFT-NOT: "+native-fpu"
// NEXT-NOT: "+hard-float-abi"
