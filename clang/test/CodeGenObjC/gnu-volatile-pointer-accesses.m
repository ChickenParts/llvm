// RUN: %clang_cc1 -x objective-c -fobjc-runtime=macosx-fragile-10.5 -triple x86_64-apple-darwin10 -fgnu-volatile-pointer-accesses -emit-llvm -o - %s | FileCheck %s --check-prefix=VOL
// RUN: %clang_cc1 -x objective-c -fobjc-runtime=macosx-fragile-10.5 -triple x86_64-apple-darwin10 -fgnu-volatile-pointer-accesses -fno-gnu-volatile-pointer-accesses -emit-llvm -o - %s | FileCheck %s --check-prefix=PLAIN
// RUN: %clang_cc1 -x objective-c -fobjc-runtime=macosx-fragile-10.5 -triple x86_64-apple-darwin10 -fobjc-gc -fgnu-volatile-pointer-accesses -DTEST_GC_READ -verify=read -emit-llvm -o /dev/null %s
// RUN: %clang_cc1 -x objective-c -fobjc-runtime=macosx-fragile-10.5 -triple x86_64-apple-darwin10 -fobjc-gc -fgnu-volatile-pointer-accesses -DTEST_GC_COPY -verify=copy -emit-llvm -o /dev/null %s

struct Pair {
  int first;
  int second;
};

__attribute__((objc_root_class))
@interface Sample {
@public
  int _value;
  struct Pair _pair;
}
@property(assign) int value;
- (int)methodValue;
@end

@implementation Sample
@dynamic value;
- (int)methodValue { return _value; }
@end

int ivar_read(Sample *p) { return p->_value; }
void ivar_write(Sample *p, int value) { p->_value = value; }
int explicit_ivar_method(Sample *p) { return [p methodValue]; }
int property_read(Sample *p) { return p.value; }
void property_write(Sample *p, int value) { p.value = value; }
void ivar_aggregate_copy(Sample *dst, Sample *src) {
  dst->_pair = src->_pair;
}

struct ContainsObject {
  id object;
  int value;
};
#if defined(TEST_GC_READ)
void unsupported_gc_aggregate_read(struct ContainsObject *p) {
  (void)*p; // read-error {{cannot compile this volatile pointer access to GC collectable aggregate yet}}
}
#endif
#if defined(TEST_GC_COPY)
void unsupported_gc_aggregate_copy(struct ContainsObject *dst,
                                   struct ContainsObject *src) {
  *dst = *src; // copy-error {{cannot compile this volatile pointer access to GC collectable aggregate yet}}
}
#endif

// VOL-LABEL: define{{.*}} i32 @ivar_read(
// VOL: load volatile i32
// VOL-LABEL: define{{.*}} void @ivar_write(
// VOL: store volatile i32
// VOL-LABEL: define{{.*}} i32 @explicit_ivar_method(
// VOL: call i32 @objc_msgSend
// VOL-LABEL: define{{.*}} i32 @property_read(
// VOL: call i32 @objc_msgSend
// VOL-LABEL: define{{.*}} void @property_write(
// VOL: call void @objc_msgSend
// VOL-LABEL: define{{.*}} void @ivar_aggregate_copy(
// VOL: call void @llvm.memcpy{{.*}}i1 true

// PLAIN-LABEL: define{{.*}} i32 @ivar_read(
// PLAIN: load i32
// PLAIN-NOT: load volatile
// PLAIN-LABEL: define{{.*}} i32 @property_read(
// PLAIN: call i32 @objc_msgSend
