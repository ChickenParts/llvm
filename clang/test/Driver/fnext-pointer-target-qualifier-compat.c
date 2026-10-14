// RUN: %clang --target=x86_64-unknown-linux-gnu -### -c %s 2>&1 | FileCheck %s --check-prefix=DEFAULT
// RUN: %clang --target=x86_64-unknown-linux-gnu -fnext-pointer-target-qualifier-compat -### -c %s 2>&1 | FileCheck %s --check-prefix=ON
// RUN: %clang --target=x86_64-unknown-linux-gnu -fno-next-pointer-target-qualifier-compat -### -c %s 2>&1 | FileCheck %s --check-prefix=OFF
// RUN: %clang --target=x86_64-unknown-linux-gnu -fnext-pointer-target-qualifier-compat -fno-next-pointer-target-qualifier-compat -### -c %s 2>&1 | FileCheck %s --check-prefix=OFF
// RUN: %clang --target=x86_64-unknown-linux-gnu -fno-next-pointer-target-qualifier-compat -fnext-pointer-target-qualifier-compat -### -c %s 2>&1 | FileCheck %s --check-prefix=ON
// RUN: %clang --target=m68k-unknown-nextstep -std=gnu89 -fnext-pointer-target-qualifier-compat -fsyntax-only %s
// RUN: not %clang --target=m68k-unknown-nextstep -std=gnu89 -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=DEFAULT-ERROR

// DEFAULT: "-cc1"
// DEFAULT-NOT: "-fnext-pointer-target-qualifier-compat"
// DEFAULT-NOT: "-fno-next-pointer-target-qualifier-compat"
// ON: "-fnext-pointer-target-qualifier-compat"
// ON-NOT: "-fno-next-pointer-target-qualifier-compat"
// OFF: "-fno-next-pointer-target-qualifier-compat"
// OFF-NOT: "-fnext-pointer-target-qualifier-compat"
// DEFAULT-ERROR: conflicting types for 'NXRegisterOps'

typedef struct { void (*proc)(); } NXRegOpsVector[];
extern void NXRegisterOps(const NXRegOpsVector);
void NXRegisterOps(NXRegOpsVector r) { (void)r; }
