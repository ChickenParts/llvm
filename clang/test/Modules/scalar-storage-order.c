// RUN: rm -rf %t
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=c11 -fmodules -fimplicit-module-maps -fmodules-cache-path=%t -I %S/Inputs/scalar-storage-order -DSYNTAX -Wscalar-storage-order -fsyntax-only -verify %s
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=c11 -fmodules -fimplicit-module-maps -fmodules-cache-path=%t -I %S/Inputs/scalar-storage-order -DCODEGEN -emit-llvm -o - %s | FileCheck %s

#include "sso.h"

// A module-local active pragma must not leak into the importer.
struct ImporterRecord {
  unsigned short value;
};

#ifdef SYNTAX
ModuleBig *module_big;
ModuleLittle *module_little;

void test_module_conversion(ModuleBig *big, ModuleLittle *little) {
  module_big = little; // expected-warning {{incompatible scalar storage order}}
  module_little = big; // expected-warning {{incompatible scalar storage order}}
}
#endif

#ifdef CODEGEN
// CHECK: @module_record ={{.*}} i16 513
struct ModuleRecord module_record = {0x0102};

// CHECK: @importer_record ={{.*}} i16 258
struct ImporterRecord importer_record = {0x0102};

// CHECK-LABEL: define{{.*}} i32 @load_module_big
// CHECK: call i32 @llvm.bswap.i32
// CHECK: ret i32
unsigned load_module_big(ModuleBig *value) { return value->value; }

// CHECK-LABEL: define{{.*}} i32 @load_module_little
// CHECK-NOT: llvm.bswap
// CHECK: ret i32
unsigned load_module_little(ModuleLittle *value) { return value->value; }
#endif
