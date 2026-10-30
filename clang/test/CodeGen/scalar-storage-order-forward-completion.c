// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=c23 -emit-llvm -o - %s | FileCheck %s --check-prefixes=COMMON,LE
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=gnu23 -emit-llvm -o - %s | FileCheck %s --check-prefixes=COMMON,LE
// RUN: %clang_cc1 -triple powerpc64-unknown-linux-gnu -std=c23 -emit-llvm -o - %s | FileCheck %s --check-prefixes=COMMON,BE
// RUN: %clang_cc1 -triple powerpc64-unknown-linux-gnu -std=gnu23 -emit-llvm -o - %s | FileCheck %s --check-prefixes=COMMON,BE

struct big;
struct little;
struct holder { struct big *b; struct little *l; };
struct big { unsigned value; } __attribute__((scalar_storage_order("big-endian")));
struct little { unsigned value; } __attribute__((scalar_storage_order("little-endian")));

// COMMON-LABEL: define{{.*}} i32 @indirect_big_load
// LE: call i32 @llvm.bswap.i32
// BE-NOT: llvm.bswap
// COMMON: ret i32
unsigned indirect_big_load(struct holder *h) { return h->b->value; }
// COMMON-LABEL: define{{.*}} void @indirect_big_store
// LE: call i32 @llvm.bswap.i32
// BE-NOT: llvm.bswap
// COMMON: store i32 {{.*}}, ptr %value
void indirect_big_store(struct holder *h, unsigned x) { h->b->value = x; }
// COMMON-LABEL: define{{.*}} i32 @direct_big_load
// LE: call i32 @llvm.bswap.i32
// BE-NOT: llvm.bswap
// COMMON: ret i32
unsigned direct_big_load(struct big *p) { return p->value; }
// COMMON-LABEL: define{{.*}} void @direct_big_store
// LE: call i32 @llvm.bswap.i32
// BE-NOT: llvm.bswap
// COMMON: store i32 {{.*}}, ptr %value
void direct_big_store(struct big *p, unsigned x) { p->value = x; }
// COMMON-LABEL: define{{.*}} i32 @indirect_little_load
// LE-NOT: llvm.bswap
// BE: call i32 @llvm.bswap.i32
// COMMON: ret i32
unsigned indirect_little_load(struct holder *h) { return h->l->value; }
// COMMON-LABEL: define{{.*}} void @indirect_little_store
// LE-NOT: llvm.bswap
// BE: call i32 @llvm.bswap.i32
// COMMON: store i32 {{.*}}, ptr %value
void indirect_little_store(struct holder *h, unsigned x) { h->l->value = x; }
// COMMON-LABEL: define{{.*}} i32 @direct_little_load
// LE-NOT: llvm.bswap
// BE: call i32 @llvm.bswap.i32
// COMMON: ret i32
unsigned direct_little_load(struct little *p) { return p->value; }
// COMMON-LABEL: define{{.*}} void @direct_little_store
// LE-NOT: llvm.bswap
// BE: call i32 @llvm.bswap.i32
// COMMON: store i32 {{.*}}, ptr %value
void direct_little_store(struct little *p, unsigned x) { p->value = x; }
