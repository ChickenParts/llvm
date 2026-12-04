// RUN: %clang -target ia16-pc-msdos -mmemory-model=small -mia16-ss-not-ds -### -c %s 2>&1 | FileCheck %s --check-prefix=IA16
// RUN: not %clang -target i386-pc-msdos -mia16-ss-not-ds -### -c %s 2>&1 | FileCheck %s --check-prefix=BAD-TARGET
// RUN: %clang -target ia16-pc-msdos -mia16-ss-not-ds -dM -E -x c /dev/null | FileCheck %s --check-prefix=MODE
// RUN: %clang -target ia16-pc-msdos -dM -E -x c /dev/null | FileCheck %s --check-prefix=NO-MODE

// IA16: "-mia16-ss-not-ds"
// BAD-TARGET: error: -mia16-ss-not-ds requires an IA-16 target
// MODE: #define __IA16_SS_NOT_DS__ 1
// NO-MODE-NOT: #define __IA16_SS_NOT_DS__
int test;
