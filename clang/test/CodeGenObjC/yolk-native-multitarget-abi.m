// RUN: %clang_cc1 -triple x86_64-unknown-none-elf -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-llvm -o - %s | FileCheck %s --check-prefix=IR
// RUN: %clang_cc1 -triple aarch64-unknown-none-elf -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-llvm -o - %s | FileCheck %s --check-prefix=IR
// RUN: %clang_cc1 -triple riscv64-unknown-none-elf -target-cpu generic-rv64 -target-feature +m -target-feature +a -target-feature +f -target-feature +d -target-feature +c -target-abi lp64d -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-llvm -o - %s | FileCheck %s --check-prefix=IR
// RUN: %clang_cc1 -triple riscv64-unknown-none-elf -target-abi lp64 -target-cpu generic-rv64 -target-feature +m -target-feature +a -target-feature +c -target-feature -f -target-feature -d -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-llvm -o - %s | FileCheck %s --check-prefix=IR
// RUN: %clang_cc1 -triple aarch64-unknown-none-elf -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-llvm -o - %s | FileCheck %s --check-prefix=A64IR
// RUN: %clang_cc1 -triple riscv64-unknown-none-elf -target-cpu generic-rv64 -target-feature +m -target-feature +a -target-feature +f -target-feature +d -target-feature +c -target-abi lp64d -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-llvm -o - %s | FileCheck %s --check-prefix=RV64IR
// RUN: %clang_cc1 -triple riscv64-unknown-none-elf -target-abi lp64 -target-cpu generic-rv64 -target-feature +m -target-feature +a -target-feature +c -target-feature -f -target-feature -d -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-llvm -o - %s | FileCheck %s --check-prefix=RV64IR
// RUN: %clang_cc1 -triple x86_64-unknown-none-elf -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -S -o - %s | FileCheck %s --check-prefix=X86
// RUN: %clang_cc1 -triple aarch64-unknown-none-elf -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -S -o - %s | FileCheck %s --check-prefix=A64
// RUN: %clang_cc1 -triple riscv64-unknown-none-elf -target-cpu generic-rv64 -target-feature +m -target-feature +a -target-feature +f -target-feature +d -target-feature +c -target-abi lp64d -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -S -o - %s | FileCheck %s --check-prefix=RV64D
// RUN: %clang -target riscv64-unknown-none-elf -march=rv64imac -mabi=lp64 -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -S -o - %s | FileCheck %s --check-prefix=RV64LP64
// RUN: %clang -target riscv64-unknown-none-elf -march=rv64imac -mabi=lp64 -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -c -o /dev/null %s
// RUN: %clang_cc1 -triple x86_64-unknown-none-elf -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-obj -o %t.x86.o %s
// RUN: %clang_cc1 -triple aarch64-unknown-none-elf -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-obj -o %t.a64.o %s
// RUN: %clang_cc1 -triple riscv64-unknown-none-elf -target-cpu generic-rv64 -target-feature +m -target-feature +a -target-feature +f -target-feature +d -target-feature +c -target-abi lp64d -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-obj -o %t.rv64.o %s
// RUN: %clang_cc1 -triple riscv64-unknown-none-elf -target-abi lp64 -target-cpu generic-rv64 -target-feature +m -target-feature +a -target-feature +c -target-feature -f -target-feature -d -x objective-c -std=c23 -ffreestanding -fobjc-runtime=yolk-1.0 -emit-obj -o %t.rv64lp64.o %s
// RUN: llvm-readobj --file-headers --sections --relocations %t.a64.o | FileCheck %s --check-prefix=A64ELF
// RUN: llvm-readobj --file-headers --sections --relocations %t.rv64.o | FileCheck %s --check-prefix=RV64ELF
// RUN: llvm-readobj --file-headers --sections --relocations %t.rv64lp64.o | FileCheck %s --check-prefix=RV64LP64ELF --implicit-check-not=EF_RISCV_FLOAT_ABI_DOUBLE

// All three targets emit the same v1 metadata and hook names. Only calls and
// relocations vary with the target C ABI.

typedef struct {
  unsigned long value;
} YolkR8;

typedef struct {
  unsigned long first;
  unsigned long second;
} YolkR16;

typedef struct {
  unsigned long first;
  unsigned long second;
  unsigned long third;
} YolkR24;

typedef struct {
  double a;
  double b;
  double c;
  double d;
} YolkFourDoubles;

__attribute__((objc_root_class))
@interface YolkABIRoot {
  void *isa;
}
+ (unsigned long)many:(unsigned long)a b:(unsigned long)b
                      c:(unsigned long)c d:(unsigned long)d
                      e:(unsigned long)e f:(unsigned long)f
                      g:(unsigned long)g h:(unsigned long)h
                      i:(unsigned long)i j:(unsigned long)j;
+ (double)floating:(float)f double:(double)d;
+ (YolkR8)return8;
+ (YolkR16)return16;
+ (YolkR24)return24;
+ (YolkFourDoubles)returnFourDoubles;
@end

@implementation YolkABIRoot
+ (unsigned long)many:(unsigned long)a b:(unsigned long)b
                      c:(unsigned long)c d:(unsigned long)d
                      e:(unsigned long)e f:(unsigned long)f
                      g:(unsigned long)g h:(unsigned long)h
                      i:(unsigned long)i j:(unsigned long)j {
  return a + b + c + d + e + f + g + h + i + j;
}
+ (double)floating:(float)f double:(double)d { return (double)f + d; }
+ (YolkR8)return8 { return (YolkR8){8}; }
+ (YolkR16)return16 { return (YolkR16){16, 16}; }
+ (YolkR24)return24 { return (YolkR24){24, 24, 24}; }
+ (YolkFourDoubles)returnFourDoubles {
  return (YolkFourDoubles){1.0, 2.0, 3.0, 4.0};
}
@end

unsigned long yolk_abi_many(void) {
  return [YolkABIRoot many:1 b:2 c:3 d:4 e:5 f:6 g:7 h:8 i:9 j:10];
}

double yolk_abi_float_double(float f, double d) {
  return [YolkABIRoot floating:f double:d];
}

YolkR8 yolk_abi_return8(void) { return [YolkABIRoot return8]; }
YolkR16 yolk_abi_return16(void) { return [YolkABIRoot return16]; }
YolkR24 yolk_abi_return24(void) { return [YolkABIRoot return24]; }
YolkFourDoubles yolk_abi_return_four_doubles(void) {
  return [YolkABIRoot returnFourDoubles];
}

// IR-DAG: section ".yolk.objc.module"
// IR-DAG: section ".yolk.objc.methods"
// IR-DAG: section ".yolk.objc.ivars"
// IR-DAG: section ".yolk.objc.class"
// IR-DAG: section ".yolk.objc.classrefs"
// IR-DAG: section ".yolk.objc.selref"
// IR-DAG: section ".yolk.objc.selectorrefs"
// IR-DAG: i32 1263292249, i16 1, i16 0, i32 48,
// IR-DAG: c"Q96@0:8Q16Q24Q32Q40Q48Q56Q64Q72Q80Q88\00"
// IR-DAG: c"{?=dddd}16@0:8\00"
// IR-LABEL: define dso_local i64 @yolk_abi_many(
// IR: call ptr @yolk_objc_get_class_v1(
// IR: call ptr @yolk_objc_resolve_v1(
// IR: call i64 %{{.*}}(ptr noundef %{{.*}}, ptr noundef %{{.*}}, i64 noundef 1, i64 noundef 2, i64 noundef 3, i64 noundef 4, i64 noundef 5, i64 noundef 6, i64 noundef 7, i64 noundef 8, i64 noundef 9, i64 noundef 10)
// IR-LABEL: define dso_local double @yolk_abi_float_double(
// IR: call double %{{.*}}(ptr noundef %{{.*}}, ptr noundef %{{.*}}, float noundef %{{.*}}, double noundef %{{.*}})
// IR-LABEL: define dso_local i64 @yolk_abi_return8(
// IR: call i64 %{{.*}}(ptr noundef %{{.*}}, ptr noundef %{{.*}})
// IR-LABEL: define dso_local {{.*}} @yolk_abi_return16(
// IR: call {{.*}} %{{.*}}(ptr noundef %{{.*}}, ptr noundef %{{.*}})
// IR-LABEL: define dso_local void @yolk_abi_return24(ptr dead_on_unwind noalias writable sret(%struct.YolkR24)
// IR: call void %{{.*}}(ptr dead_on_unwind writable sret(%struct.YolkR24)
// A64IR-LABEL: define dso_local [2 x i64] @yolk_abi_return16()
// A64IR: call [2 x i64] %{{.*}}(ptr noundef %{{.*}}, ptr noundef %{{.*}})
// A64IR-LABEL: define dso_local void @yolk_abi_return24(ptr dead_on_unwind noalias writable sret(%struct.YolkR24)
// RV64IR-LABEL: define dso_local i64 @yolk_abi_return8()
// RV64IR-LABEL: define dso_local [2 x i64] @yolk_abi_return16()
// RV64IR-LABEL: define dso_local void @yolk_abi_return24(ptr dead_on_unwind noalias writable sret(%struct.YolkR24)
// A64IR-LABEL: define dso_local %struct.YolkFourDoubles @yolk_abi_return_four_doubles()
// A64IR: call %struct.YolkFourDoubles %{{.*}}(ptr noundef %{{.*}}, ptr noundef %{{.*}})
// RV64IR-LABEL: define dso_local void @yolk_abi_return_four_doubles(ptr dead_on_unwind noalias writable sret(%struct.YolkFourDoubles)
// RV64IR: call void %{{.*}}(ptr dead_on_unwind writable sret(%struct.YolkFourDoubles)
// X86-LABEL: yolk_abi_many:
// X86: callq *
// A64-LABEL: yolk_abi_many:
// A64: str x13, [x10]
// A64: str x12, [x10, #8]
// A64: blr
// A64-LABEL: yolk_abi_float_double:
// A64: ldr s0,
// A64: ldr d1,
// A64: blr
// A64-LABEL: yolk_abi_return24:
// A64: str x8, [sp]
// A64: blr
// A64-LABEL: yolk_abi_return_four_doubles:
// A64: blr
// A64: str d0, [sp,
// A64: str d1, [sp,
// A64: str d2, [sp,
// A64: str d3, [sp,
// RV64D-LABEL: yolk_abi_many:
// RV64D: sd a2, 24(a3)
// RV64D: jalr
// RV64D-LABEL: yolk_abi_float_double:
// RV64D: flw fa0,
// RV64D: fld fa1,
// RV64D: jalr
// RV64D-LABEL: yolk_abi_return24:
// RV64D: sd a0,
// RV64D: jalr
// RV64D-LABEL: yolk_abi_return_four_doubles:
// RV64D: sd a0,
// RV64D: jalr
// RV64LP64-LABEL: yolk_abi_float_double:
// RV64LP64: sw a0,
// RV64LP64: sd a1,
// RV64LP64: jalr
// A64ELF: Format: elf64-littleaarch64
// A64ELF: Flags [ (0x0)
// A64ELF-DAG: Name: .yolk.objc.module
// A64ELF-DAG: Name: .yolk.objc.selref
// A64ELF: Name: .rela.yolk.objc.module
// RV64ELF: Format: elf64-littleriscv
// RV64ELF: Flags [ (0x5)
// RV64ELF: EF_RISCV_FLOAT_ABI_DOUBLE (0x4)
// RV64ELF-DAG: Name: .yolk.objc.module
// RV64ELF-DAG: Name: .yolk.objc.selref
// RV64ELF: Name: .rela.yolk.objc.module
// RV64LP64ELF: Format: elf64-littleriscv
// RV64LP64ELF: Flags [ (0x1)
// RV64LP64ELF: EF_RISCV_RVC (0x1)
