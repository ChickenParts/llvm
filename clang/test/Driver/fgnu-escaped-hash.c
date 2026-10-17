// RUN: %clang --target=x86_64-unknown-linux-gnu -### -c %s 2>&1 | FileCheck %s --check-prefix=DEFAULT
// RUN: %clang --target=x86_64-unknown-linux-gnu -fgnu-escaped-hash -### -c %s 2>&1 | FileCheck %s --check-prefix=ON
// RUN: %clang --target=x86_64-unknown-linux-gnu -fno-gnu-escaped-hash -### -c %s 2>&1 | FileCheck %s --check-prefix=OFF
// RUN: %clang --target=x86_64-unknown-linux-gnu -fgnu-escaped-hash -fno-gnu-escaped-hash -### -c %s 2>&1 | FileCheck %s --check-prefix=OFF
// RUN: %clang --target=x86_64-unknown-linux-gnu -fno-gnu-escaped-hash -fgnu-escaped-hash -### -c %s 2>&1 | FileCheck %s --check-prefix=ON

// DEFAULT: "-cc1"
// DEFAULT-NOT: "-fgnu-escaped-hash"
// DEFAULT-NOT: "-fno-gnu-escaped-hash"
// ON: "-fgnu-escaped-hash"
// ON-NOT: "-fno-gnu-escaped-hash"
// OFF: "-cc1"
// OFF-NOT: "-fgnu-escaped-hash"
