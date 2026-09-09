// RUN: %clang_cc1 -triple ia16-none-elf -mmemory-model=small -Wno-non-pod-varargs -emit-llvm -o - %s | FileCheck %s
// RUN: %clang_cc1 -triple ia16-none-elf -mmemory-model=large -Wno-non-pod-varargs -emit-llvm -o - %s | FileCheck %s
// Nontrivial records use an indirect SS pointer slot, not an inline record.
// CHECK-LABEL: define {{.*}}@_Z4readiz(
// CHECK: %[[CURSOR:.*]] = load ptr addrspace(2), ptr{{( addrspace\(3\))?}} %ap.ascast
// CHECK: getelementptr inbounds i8, ptr addrspace(2) %[[CURSOR]], i{{16|32}} 2
// CHECK: %[[OBJECT:.*]] = load ptr addrspace(2), ptr addrspace(2) %[[CURSOR]]
// CHECK: @llvm.memcpy.{{.*}}(ptr{{.*}}, ptr addrspace(2) align 2 %[[OBJECT]],
struct Value { int n; Value(const Value &); ~Value(); };
int read(int n, ...) {
  __builtin_va_list ap;
  __builtin_va_start(ap, n);
  Value v = __builtin_va_arg(ap, Value);
  __builtin_va_end(ap);
  return v.n;
}
