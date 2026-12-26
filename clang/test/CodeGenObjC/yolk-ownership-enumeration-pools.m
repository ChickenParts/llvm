// RUN: %clang_cc1 -triple x86_64-unknown-none -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-llvm -o - %s | FileCheck %s --check-prefix=IR --implicit-check-not=objc_msgSend --implicit-check-not=objc_msg_lookup --implicit-check-not=objc_setProperty --implicit-check-not=objc_autoreleasePool --implicit-check-not=NSAutoreleasePool --implicit-check-not=__objc_exec_class
// RUN: %clang_cc1 -triple aarch64-unknown-none-elf -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-llvm -o /dev/null %s
// RUN: %clang_cc1 -triple riscv64-unknown-none-elf -target-cpu generic-rv64 -target-feature +m -target-feature +a -target-feature +f -target-feature +d -target-feature +c -target-abi lp64d -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-llvm -o /dev/null %s
// RUN: %clang_cc1 -triple riscv64-unknown-none-elf -target-abi lp64 -target-cpu generic-rv64 -target-feature -f -target-feature -d -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-llvm -o /dev/null %s
// RUN: %clang -target aarch64-unknown-none-elf -mgeneral-regs-only -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -c -o /dev/null %s
// RUN: %clang_cc1 -triple x86_64-unknown-none -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-obj -o %t.o %s
// RUN: llvm-readobj --sections --relocations %t.o | FileCheck %s --check-prefix=ELF

typedef struct YolkClass *Class;

__attribute__((objc_root_class))
@interface YolkOwnedRoot {
  Class isa;
  id retainedObject;
  id copiedObject;
  long plainValue;
}
@property(nonatomic, retain) id retainedObject;
@property(nonatomic, copy) id copiedObject;
@property(nonatomic) long plainValue;
@end

@implementation YolkOwnedRoot
@synthesize retainedObject;
@synthesize copiedObject;
@synthesize plainValue;
@end

void yolk_enumerate_paths(id collection, id stop) {
  for (id item in collection) {
    if (!item)
      continue;
    if (item == stop)
      break;
  }
}

id yolk_pool_return(id value) {
  @autoreleasepool {
    if (value)
      return value;
  }
  return (id)0;
}

void yolk_pool_loop(id collection, id stop) {
  for (id item in collection) {
    @autoreleasepool {
      if (!item)
        continue;
      if (item == stop)
        break;
    }
  }
}

// IR-DAG: call void @yolk_objc_set_property_v1(ptr {{.*}}, i64 {{.*}}, ptr {{.*}}, i1{{( noundef)? zeroext}} false)
// IR-DAG: call void @yolk_objc_set_property_v1(ptr {{.*}}, i64 {{.*}}, ptr {{.*}}, i1{{( noundef)? zeroext}} true)
// IR-DAG: i32 100
// IR-DAG: section ".yolk.objc.module"
// IR-LABEL: define internal void {{.*}}setPlainValue:
// IR-NOT: @yolk_objc_set_property_v1
// IR: store i64
// IR-LABEL: define{{.*}} void @yolk_enumerate_paths(
// IR: call i64 @yolk_objc_enumerate_v1(
// IR: call void @yolk_objc_enumeration_mutation_v1(
// IR: call i64 @yolk_objc_enumerate_v1(
// IR-LABEL: define{{.*}} ptr @yolk_pool_return(
// IR: call ptr @yolk_objc_pool_push_v1()
// IR: call void @yolk_objc_pool_pop_v1(ptr {{.*}})
// IR-LABEL: define{{.*}} void @yolk_pool_loop(
// IR: call ptr @yolk_objc_pool_push_v1()
// IR: call void @yolk_objc_pool_pop_v1(ptr {{.*}})
// ELF-DAG: Name: .yolk.objc.module
// ELF-DAG: Name: .yolk.objc.class
// ELF-DAG: Name: .rela.text
// ELF-DAG: R_X86_64_PLT32 yolk_objc_set_property_v1
// ELF-DAG: R_X86_64_PLT32 yolk_objc_enumerate_v1
// ELF-DAG: R_X86_64_PLT32 yolk_objc_enumeration_mutation_v1
// ELF-DAG: R_X86_64_PLT32 yolk_objc_pool_push_v1
// ELF-DAG: R_X86_64_PLT32 yolk_objc_pool_pop_v1
