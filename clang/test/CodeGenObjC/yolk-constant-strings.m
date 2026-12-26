// RUN: %clang -target x86_64-unknown-none -ffreestanding -fobjc-runtime=yolk-1.0 -fno-objc-arc -S -emit-llvm %s -o - | FileCheck %s --check-prefix=IR --implicit-check-not=objc_msgSend --implicit-check-not=__objc_exec_class --implicit-check-not=__CFConstantString
// RUN: %clang -target aarch64-unknown-none-elf -mgeneral-regs-only -ffreestanding -fobjc-runtime=yolk-1.0 -fno-objc-arc -S -emit-llvm %s -o /dev/null
// RUN: %clang -target riscv64-unknown-none-elf -march=rv64imac -mabi=lp64 -ffreestanding -fobjc-runtime=yolk-1.0 -fno-objc-arc -S -emit-llvm %s -o /dev/null
// RUN: %clang -target x86_64-unknown-none -ffreestanding -fobjc-runtime=yolk-1.0 -fno-objc-arc -fconstant-string-class=ToolkitString -S -emit-llvm %s -o - | FileCheck %s --check-prefix=CUSTOM
// RUN: %clang -target x86_64-unknown-none -ffreestanding -fobjc-runtime=yolk-1.0 -fno-objc-arc -c %s -o %t.o
// RUN: llvm-readobj --sections --relocations --symbols %t.o | FileCheck %s --check-prefix=ELF --implicit-check-not=objc_msgSend --implicit-check-not=__objc_exec_class --implicit-check-not=__CFConstantString

id global = @"hi\0\xc3\xa9";
id same(void) { return @"hi\0\xc3\xa9"; }
id other(void) { return @"hello"; }

// IR-DAG: [[BYTES:@[^ ]+]] = private constant [6 x i8] c"hi\00\C3\A9\00", section ".yolk.objc.string.bytes"
// IR-DAG: [[OBJECT:@[^ ]+]] = private global { ptr, i32, i32, ptr, i64 } { ptr null, i32 -1, i32 0, ptr [[BYTES]], i64 5 }, section ".yolk.objc.string.object"
// IR-DAG: c"YolkConstantString\00"
// IR-DAG: @global ={{.*}} global ptr [[OBJECT]]
// IR-DAG: constant { i32, i16, i16, i32, i32, i64, ptr, i64, ptr } { i32 1263292249, i16 1, i16 0, i32 48, i32 2,
// IR-DAG: constant { i32, i16, i16, i32, i32, ptr, i64, ptr } { i32 1263292249, i16 1, i16 0, i32 40, i32 2, ptr {{.*}}, i64 2, ptr {{.*}} }, section ".yolk.objc.extension"
// IR-LABEL: define{{.*}} @same(
// IR: ret ptr [[OBJECT]]
// CUSTOM: c"ToolkitString\00"
// ELF-DAG: Name: .yolk.objc.string.bytes
// ELF-DAG: Name: .yolk.objc.string.object
// ELF-DAG: Name: .yolk.objc.string
// ELF-DAG: Name: .yolk.objc.module
// ELF-DAG: Name: .yolk.objc.extension
