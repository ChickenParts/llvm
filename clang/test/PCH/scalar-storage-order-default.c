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

// A PCH is a precompiled textual prefix. Pragma state active at the end of the
// header must therefore be restored for declarations parsed after the PCH.
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -DPRAGMA_HEADER -emit-pch -o %t.pragma %s
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -DPRAGMA_USE -include-pch %t.pragma -emit-llvm -o - %s | FileCheck %s --check-prefix=PRAGMA

// `default` means the command-line default, not necessarily native order. Make
// that distinction survive PCH serialization as well.
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -fsso-struct=big-endian -DDEFAULT_HEADER -emit-pch -o %t.default %s
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -fsso-struct=big-endian -DDEFAULT_USE -include-pch %t.default -emit-llvm -o - %s | FileCheck %s --check-prefix=DEFAULT

#if defined(PRAGMA_HEADER)
#undef PRAGMA_HEADER

#pragma scalar_storage_order big-endian

#elif defined(PRAGMA_USE)

struct AfterPCH {
  int value;
};

// PRAGMA-LABEL: define{{.*}} i32 @load_after_pch
// PRAGMA: [[RAW:%.*]] = load i32, ptr
// PRAGMA: [[SWAP:%.*]] = call i32 @llvm.bswap.i32(i32 [[RAW]])
// PRAGMA: ret i32 [[SWAP]]
int load_after_pch(struct AfterPCH *object) { return object->value; }

#elif defined(DEFAULT_HEADER)
#undef DEFAULT_HEADER

#pragma scalar_storage_order little-endian
#pragma scalar_storage_order default

#elif defined(DEFAULT_USE)

struct AfterDefaultPCH {
  int value;
};

// DEFAULT-LABEL: define{{.*}} i32 @load_after_default_pch
// DEFAULT: [[DEFAULT_RAW:%.*]] = load i32, ptr
// DEFAULT: [[DEFAULT_SWAP:%.*]] = call i32 @llvm.bswap.i32(i32 [[DEFAULT_RAW]])
// DEFAULT: ret i32 [[DEFAULT_SWAP]]
int load_after_default_pch(struct AfterDefaultPCH *object) {
  return object->value;
}

#else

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
#endif
