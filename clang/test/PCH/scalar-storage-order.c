// Test semantic analysis without a PCH.
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -include %s -fsyntax-only -verify %s

// Test semantic analysis after serializing both record and typedef attributes.
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -emit-pch -o %t.sema %s
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -include-pch %t.sema -fsyntax-only -verify %s

// Test CodeGen both textually and through a PCH built under the same macro
// environment. Both reverse-order views must still produce byte swaps.
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -DCODEGEN -include %s -emit-llvm -o - %s | FileCheck %s --check-prefix=IR
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -DCODEGEN -emit-pch -o %t.codegen %s
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -DCODEGEN -include-pch %t.codegen -emit-llvm -o - %s | FileCheck %s --check-prefix=IR

#ifndef HEADER
#define HEADER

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

#else

#ifndef CODEGEN

int *bad_record_address(void) {
  return &record_object.value; // expected-error {{cannot take address of scalar with reverse storage order}}
}

int *bad_typedef_address(void) {
  return &view_object.value; // expected-error {{cannot take address of scalar with reverse storage order}}
}

void bad_pointer_conversion(BigView *view) {
  take_native(view); // expected-warning {{incompatible scalar storage order}}
}

#else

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

#endif
#endif
