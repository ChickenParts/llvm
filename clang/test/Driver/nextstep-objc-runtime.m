// RUN: %clang -### --target=m68k-next-nextstep -fsyntax-only %s 2>&1 \
// RUN:   | FileCheck %s --check-prefix=DEFAULT-OBJC \
// RUN:       --implicit-check-not=-fobjc-runtime=gnustep
// RUN: %clang -### --target=m68k-next-nextstep \
// RUN:   -fobjc-runtime=macosx-fragile-10.0 -fsyntax-only %s 2>&1 \
// RUN:   | FileCheck %s --check-prefix=EXPLICIT-OBJC
// RUN: %clang -### --target=m68k-next-nextstep -fnext-runtime \
// RUN:   -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=NEXTFLAG-OBJC
// RUN: %clang -### --target=x86_64-apple-macosx10.15 -fnext-runtime \
// RUN:   -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=DARWIN-NEXTFLAG
// RUN: %clang -### --target=m68k-unknown-unknown-macho -fnext-runtime \
// RUN:   -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=GENERIC-NEXTFLAG
// RUN: not %clang -### --target=m68k-next-nextstep -fobjc-nonfragile-abi \
// RUN:   -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=NONFRAGILE-OBJC

// DEFAULT-OBJC: "-fobjc-runtime=macosx-fragile"
// EXPLICIT-OBJC: "-fobjc-runtime=macosx-fragile-10.0"
// NEXTFLAG-OBJC: "-fobjc-runtime=macosx-fragile"
// DARWIN-NEXTFLAG: "-fobjc-runtime=macosx-10.15.0"
// GENERIC-NEXTFLAG: "-fobjc-runtime=macosx"
// NONFRAGILE-OBJC: error: unsupported option '-fobjc-nonfragile-abi' for target 'm68k-next-nextstep'

@interface NextStepRuntimeProbe
@end
