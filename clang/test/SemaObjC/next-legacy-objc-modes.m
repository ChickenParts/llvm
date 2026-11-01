// RUN: not %clang_cc1 -x c -fnext-legacy-objc -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=MODE
// RUN: not %clang_cc1 -x ir -fnext-legacy-objc -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=MODE
// RUN: not %clang_cc1 -x objective-c++ -fnext-legacy-objc -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=MODE
// RUN: not %clang_cc1 -x objective-c -fobjc-runtime=gnustep-2.0 -fobjc-arc -fnext-legacy-objc -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=ARC
// MODE: error: {{.*}}-fnext-legacy-objc{{.*}}Objective-C
// ARC: error: {{.*}}-fnext-legacy-objc{{.*}}-fobjc-arc
