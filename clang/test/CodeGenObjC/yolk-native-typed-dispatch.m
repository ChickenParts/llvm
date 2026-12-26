// RUN: %clang_cc1 -triple x86_64-unknown-none -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-llvm -o - %s | FileCheck %s --check-prefix=YOLK
// RUN: %clang_cc1 -triple x86_64-unknown-none -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-llvm -o - %s | FileCheck %s --check-prefix=BOOL
// RUN: %clang_cc1 -triple aarch64-unknown-none-elf -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-llvm -o /dev/null %s
// RUN: %clang_cc1 -triple riscv64-unknown-none-elf -target-cpu generic-rv64 -target-feature +m -target-feature +a -target-feature +f -target-feature +d -target-feature +c -target-abi lp64d -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-llvm -o /dev/null %s
// RUN: %clang_cc1 -triple riscv64-unknown-none-elf -target-abi lp64 -target-cpu generic-rv64 -target-feature -f -target-feature -d -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-llvm -o /dev/null %s
//
// These are **compiler IR** checks. No runtime or kernel FPU state has been
// qualified; do not equate IR emission with QEMU guest execution.
//
// YOLK-DAG: section ".yolk.objc.module"
// YOLK-DAG: section ".yolk.objc.selref"
// YOLK-DAG: call ptr @yolk_objc_get_class_v1(
// YOLK-DAG: call ptr @yolk_objc_resolve_v1(
// YOLK-DAG: call ptr @yolk_objc_get_metaclass_v1(
// YOLK-DAG: call ptr @yolk_objc_resolve_super_v1(
// YOLK-DAG: yolk.nil
// YOLK-DAG: phi i64
// YOLK-NOT: __objc_exec_class
// YOLK-NOT: objc_msg_lookup
// YOLK-NOT: objc_msgSend

typedef struct YolkRuntimeClass *Class;
typedef struct YolkRuntimeSelector *SEL;
typedef struct {
  unsigned long x;
  unsigned long y;
  unsigned long z;
} YolkTriple;

__attribute__((objc_root_class))
@interface YolkDispatchRoot {
  Class isa;
  unsigned long seed;
}
+ (unsigned long)stamp;
- (void)setSeed:(unsigned long)value;
- (unsigned long)read;
+ (YolkTriple)largeReturn:(unsigned long)value;
+ (double)twice:(double)value;
+ (unsigned long)tenA:(unsigned long)a b:(unsigned long)b
    c:(unsigned long)c d:(unsigned long)d e:(unsigned long)e
    f:(unsigned long)f g:(unsigned long)g h:(unsigned long)h
    i:(unsigned long)i j:(unsigned long)j;
@end

@interface YolkDispatchChild : YolkDispatchRoot
+ (unsigned long)stamp;
- (unsigned long)read;
@end

@implementation YolkDispatchRoot
+ (unsigned long)stamp { return 0x594f4c4bUL; }
- (void)setSeed:(unsigned long)value { seed = value; }
- (unsigned long)read { return seed; }
+ (YolkTriple)largeReturn:(unsigned long)value {
  YolkTriple result = {value, value + 1UL, value + 2UL};
  return result;
}
+ (double)twice:(double)value { return value + value; }
+ (unsigned long)tenA:(unsigned long)a b:(unsigned long)b
    c:(unsigned long)c d:(unsigned long)d e:(unsigned long)e
    f:(unsigned long)f g:(unsigned long)g h:(unsigned long)h
    i:(unsigned long)i j:(unsigned long)j {
  return a+b+c+d+e+f+g+h+i+j;
}
@end

@implementation YolkDispatchChild
+ (unsigned long)stamp { return [super stamp] + 1UL; }
- (unsigned long)read { return [super read] + 2UL; }
@end

unsigned long yolk_native_integer_send(YolkDispatchChild *child) {
  [child setSeed:11UL];
  return [child read] + [YolkDispatchChild stamp];
}

YolkTriple yolk_native_large_return(void) {
  return [YolkDispatchRoot largeReturn:7UL];
}

double yolk_native_fp_return(double value) {
  return [YolkDispatchRoot twice:value];
}

unsigned long yolk_native_stack_args(void) {
  return [YolkDispatchRoot tenA:1UL b:2UL c:3UL d:4UL e:5UL
                              f:6UL g:7UL h:8UL i:9UL j:10UL];
}

// BOOL-LABEL: define{{.*}} i1 @yolk_native_bool_send(
// BOOL: [[IMP:%.*]] = call ptr @yolk_objc_resolve_v1(
// BOOL: [[RESULT:%.*]] = call{{.*}} i1 [[IMP]](
// BOOL: phi i1 [ [[RESULT]], %yolk.send ], [ false, %yolk.nil ]
__attribute__((objc_root_class))
@interface YolkBoolRoot {
  Class isa;
}
- (_Bool)flag;
@end

_Bool yolk_native_bool_send(YolkBoolRoot *root) {
  return [root flag];
}
