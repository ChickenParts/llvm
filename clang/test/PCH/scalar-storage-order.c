// Test both textual inclusion and PCH deserialization.
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=c11 -include %s -DSYNTAX -Wscalar-storage-order -fsyntax-only -verify %s
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=c11 -include %s -DCODEGEN -emit-llvm -o - %s | FileCheck %s
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=c11 -emit-pch -o %t %s
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=c11 -include-pch %t -DSYNTAX -Wscalar-storage-order -fsyntax-only -verify %s
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=c11 -include-pch %t -DCODEGEN -emit-llvm -o - %s | FileCheck %s

#ifndef SCALAR_STORAGE_ORDER_PCH_HEADER
#define SCALAR_STORAGE_ORDER_PCH_HEADER

struct Payload {
  unsigned value;
  unsigned short words[2];
};

typedef struct Payload
    __attribute__((scalar_storage_order("big-endian"))) BigPayload;
typedef struct Payload
    __attribute__((scalar_storage_order("little-endian"))) LittlePayload;

// Leave the pragma active deliberately. A PCH must be semantically equivalent
// to a textual include, so records declared after -include-pch must inherit it.
#pragma scalar_storage_order big-endian

#else

struct AfterPCH {
  unsigned short value;
};

#ifdef SYNTAX
BigPayload *big_payload;
LittlePayload *little_payload;

void test_conversions(BigPayload *big, LittlePayload *little) {
  big_payload = little; // expected-warning {{incompatible scalar storage order}}
  little_payload = big; // expected-warning {{incompatible scalar storage order}}
}

void test_addresses(BigPayload *value) {
  unsigned short *words = value->words; // expected-warning {{address of array with reverse scalar storage order requested}}
  (void)words;
  (void)&value->value; // expected-error {{cannot take address of scalar with reverse storage order}}
}
#endif

#ifdef CODEGEN
// CHECK: @after_pch ={{.*}} i16 513
struct AfterPCH after_pch = {0x0102};

// CHECK-LABEL: define{{.*}} i32 @load_pch_big
// CHECK: call i32 @llvm.bswap.i32
// CHECK: ret i32
unsigned load_pch_big(BigPayload *value) { return value->value; }

// CHECK-LABEL: define{{.*}} i32 @load_pch_little
// CHECK-NOT: llvm.bswap
// CHECK: ret i32
unsigned load_pch_little(LittlePayload *value) { return value->value; }
#endif

#endif
