// RUN: %clang -### -fsyntax-only -fnext-legacy-objc %s 2>&1 | FileCheck %s --check-prefix=FORWARD
// RUN: %clang -### -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=DEFAULT
// RUN: not %clang -target x86_64-unknown-linux-gnu -x c -fnext-legacy-objc -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=MODE
// RUN: not %clang -target x86_64-unknown-linux-gnu -x assembler -fnext-legacy-objc -c %s -o %t.o 2>&1 | FileCheck %s --check-prefix=MODE
// RUN: not %clang -target x86_64-unknown-linux-gnu -x objective-c++ -fnext-legacy-objc -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=MODE
// RUN: not %clang -target x86_64-unknown-linux-gnu -x objective-c -fobjc-runtime=gnustep-2.0 -fobjc-arc -fnext-legacy-objc -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=ARC
// FORWARD: "-cc1" {{.*}} "-fnext-legacy-objc"
// DEFAULT: "-cc1"
// DEFAULT-NOT: "-fnext-legacy-objc"
// MODE: error: {{.*}}-fnext-legacy-objc{{.*}}Objective-C
// ARC: error: {{.*}}-fnext-legacy-objc{{.*}}-fobjc-arc
