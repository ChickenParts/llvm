// RUN: %clang --target=x86_64-unknown-none -x objective-c -fobjc-runtime=yolk-1.0 -### -c %s 2>&1 | FileCheck %s --check-prefix=DRIVER
// RUN: %clang --target=x86_64-unknown-none -x objective-c -fobjc-runtime=yolk -### -c %s 2>&1 | FileCheck %s --check-prefix=DRIVER-UNVERSIONED
// RUN: not %clang --target=x86_64-unknown-none -x objective-c -fobjc-runtime=yolk-2.0 -### -c %s 2>&1 | FileCheck %s --check-prefix=BAD
//
// DRIVER: "-fobjc-runtime=yolk-1.0"
// DRIVER-UNVERSIONED: "-fobjc-runtime=yolk"
// BAD: error: unknown or ill-formed Objective-C runtime
//
// This must remain an opt-in compiler mode, not the default on Linux or a
// synonym of -fgnu-runtime. No implicit runtime archive may be added.
__attribute__((objc_root_class))
@interface YolkBase
- (int)meaning;
@end
@implementation YolkBase
- (int)meaning { return 42; }
@end
