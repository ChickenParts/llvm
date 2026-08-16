// RUN: rm -rf %t
// RUN: split-file %s %t
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -fmodules -fimplicit-module-maps -fmodules-cache-path=%t/cache -I %t -emit-llvm -o - %t/use.c | FileCheck %s --check-prefix=IR
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -fmodules -fimplicit-module-maps -fmodules-cache-path=%t/cache-sema -I %t -fsyntax-only -verify %t/use-sema.c

// Module serialization must preserve both a directly attributed record and an
// attributed typedef view. The latter is especially important because its
// effective order lives in typedef sugar rather than on the shared RecordDecl.

//--- module.modulemap
module ScalarStorageOrder {
  header "scalar-storage-order.h"
  export *
}

//--- scalar-storage-order.h
#ifndef SCALAR_STORAGE_ORDER_H
#define SCALAR_STORAGE_ORDER_H

struct __attribute__((scalar_storage_order("big-endian"))) RecordAttr {
  int value;
};

struct Shared {
  int value;
};

typedef struct Shared
    __attribute__((scalar_storage_order("big-endian"))) BigView;

extern struct RecordAttr record_object;
extern BigView view_object;
void take_native(struct Shared *);

#endif

//--- use.c
#include "scalar-storage-order.h"

// IR-LABEL: define{{.*}} i32 @load_record
// IR: [[RECORD:%.*]] = load i32, ptr
// IR: [[RECORD_SWAP:%.*]] = call i32 @llvm.bswap.i32(i32 [[RECORD]])
// IR: ret i32 [[RECORD_SWAP]]
int load_record(void) { return record_object.value; }

// IR-LABEL: define{{.*}} i32 @load_typedef
// IR: [[TYPEDEF:%.*]] = load i32, ptr
// IR: [[TYPEDEF_SWAP:%.*]] = call i32 @llvm.bswap.i32(i32 [[TYPEDEF]])
// IR: ret i32 [[TYPEDEF_SWAP]]
int load_typedef(void) { return view_object.value; }

//--- use-sema.c
#include "scalar-storage-order.h"

int *bad_record_address(void) {
  return &record_object.value; // expected-error {{cannot take address of scalar with reverse storage order}}
}

int *bad_typedef_address(void) {
  return &view_object.value; // expected-error {{cannot take address of scalar with reverse storage order}}
}

void bad_pointer_conversion(BigView *view) {
  take_native(view); // expected-warning {{incompatible scalar storage order}}
}
