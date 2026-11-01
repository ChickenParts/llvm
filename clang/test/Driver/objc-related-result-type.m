// RUN: %clang -### -fsyntax-only -fno-objc-infer-related-result-type %s 2>&1 | FileCheck %s --check-prefix=DISABLED
// RUN: %clang -### -fsyntax-only -fobjc-infer-related-result-type -fno-objc-infer-related-result-type %s 2>&1 | FileCheck %s --check-prefix=DISABLED
// RUN: %clang -### -fsyntax-only -fno-objc-infer-related-result-type -fobjc-infer-related-result-type %s 2>&1 | FileCheck %s --check-prefix=ENABLED
// RUN: %clang -### -rewrite-objc %s 2>&1 | FileCheck %s --check-prefix=DISABLED
// RUN: %clang -### -rewrite-objc -fobjc-infer-related-result-type %s 2>&1 | FileCheck %s --check-prefix=ENABLED
// DISABLED-NOT: argument unused
// DISABLED: "-cc1" {{.*}} "-fno-objc-infer-related-result-type"
// ENABLED-NOT: argument unused
// ENABLED: "-cc1"
// ENABLED-NOT: "-fno-objc-infer-related-result-type"

