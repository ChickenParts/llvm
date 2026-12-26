// RUN: %clang_cc1 -triple x86_64-unknown-none-elf -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-llvm -o - %s | FileCheck %s --check-prefix=IR --implicit-check-not=NSArray --implicit-check-not=NSDictionary --implicit-check-not=NSNumber
// RUN: %clang_cc1 -triple aarch64-unknown-none-elf -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-llvm -o /dev/null %s
// RUN: %clang_cc1 -triple riscv64-unknown-none-elf -target-cpu generic-rv64 -target-feature +m -target-feature +a -target-feature +f -target-feature +d -target-feature +c -target-abi lp64d -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-llvm -o /dev/null %s
// RUN: %clang_cc1 -triple riscv64-unknown-none-elf -target-abi lp64 -target-cpu generic-rv64 -target-feature -f -target-feature -d -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-llvm -o /dev/null %s
// RUN: %clang_cc1 -triple x86_64-unknown-none-elf -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-obj -o %t.o %s

__attribute__((objc_root_class))
@interface YolkRoot {
  Class isa;
}
@end

@interface YolkArray : YolkRoot
+ (YolkArray *)arrayWithObjects:(const id [])objects count:(unsigned long)count;
@end

@interface YolkDictionary : YolkRoot
+ (YolkDictionary *)dictionaryWithObjects:(const id [])objects
                                    forKeys:(const id [])keys
                                      count:(unsigned long)count;
@end

@interface YolkNumber : YolkRoot
+ (YolkNumber *)numberWithBool:(_Bool)value;
+ (YolkNumber *)numberWithChar:(char)value;
+ (YolkNumber *)numberWithInt:(int)value;
+ (YolkNumber *)numberWithDouble:(double)value;
@end

#define YES __objc_yes

_Static_assert(__builtin_types_compatible_p(__typeof__(@[ (id)0 ]), YolkArray *),
               "array literals have the YolkArray type");
_Static_assert(__builtin_types_compatible_p(__typeof__(@{ (id)0 : (id)0 }),
                                            YolkDictionary *),
               "dictionary literals have the YolkDictionary type");
_Static_assert(__builtin_types_compatible_p(__typeof__(@42), YolkNumber *),
               "numeric literals have the YolkNumber type");

YolkArray *array_literals(id first, id second) {
  return @[first, second];
}

YolkArray *empty_array_literal(void) { return @[]; }

YolkDictionary *dictionary_literals(id key, id value) {
  return @{key : value, @"nested" : @[value]};
}

YolkDictionary *empty_dictionary_literal(void) { return @{}; }

YolkArray *nested_literals(id object) {
  return @[ @{object : @42}, @[@1.5, @'c', @YES, @(42)] ];
}

// IR-DAG: c"YolkArray\00"
// IR-DAG: c"YolkDictionary\00"
// IR-DAG: c"YolkNumber\00"
// IR-DAG: c"arrayWithObjects:count:\00"
// IR-DAG: c"dictionaryWithObjects:forKeys:count:\00"
// IR-DAG: c"numberWithInt:\00"
// IR-DAG: c"numberWithDouble:\00"
// IR-DAG: c"numberWithChar:\00"
// IR-DAG: c"numberWithBool:\00"
