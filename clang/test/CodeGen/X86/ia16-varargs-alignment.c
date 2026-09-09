// RUN: %clang -target ia16-none-elf -mmemory-model=small -S -emit-llvm %s -o - | FileCheck %s
// RUN: %clang -target ia16-none-elf -mmemory-model=small -O0 -c %s -o /dev/null
// RUN: %clang -target ia16-none-elf -mmemory-model=large -S -emit-llvm %s -o - | FileCheck %s
// RUN: %clang -target ia16-none-elf -mmemory-model=large -O0 -c %s -o /dev/null
// CHECK-LABEL: define {{.*}}@read_aligned(
// CHECK: alloca %struct.A, align 8, addrspace(2)
// CHECK: getelementptr inbounds i8, ptr addrspace(2) {{.*}}, i{{16|32}} 8
// CHECK: @llvm.memcpy.{{.*}}(ptr{{.*}} align 8 {{.*}}, ptr addrspace(2) align 2
// CHECK-LABEL: define {{.*}}@send_aligned(ptr addrspace(2) {{.*}}byval(%struct.A) align 2
// CHECK: @read_aligned(i16 {{.*}}1, ptr addrspace(2) {{.*}}byval(%struct.A) align 2
// CHECK-LABEL: define {{.*}}@take_aligned(ptr addrspace(2) {{.*}}byval(%struct.A) align 2
// CHECK: alloca %struct.A, align 8, addrspace(2)
// CHECK: @llvm.memcpy.{{.*}}(ptr{{.*}} align 8 {{.*}}, ptr{{.*}} align 2
struct __attribute__((aligned(8))) A { int n; };
int read_aligned(int n, ...) {
 __builtin_va_list ap;
 __builtin_va_start(ap, n);
 struct A a = __builtin_va_arg(ap, struct A);
 __builtin_va_end(ap);
 return a.n;
}
int send_aligned(struct A a) { return read_aligned(1, a); }
int take_aligned(struct A a) { return a.n; }

struct Empty {};
int read_empty(int n, ...) {
 __builtin_va_list ap;
 __builtin_va_start(ap, n);
 (void)__builtin_va_arg(ap, struct Empty);
 int value = __builtin_va_arg(ap, int);
 __builtin_va_end(ap);
 return value;
}
// CHECK-LABEL: define {{.*}}@read_empty(
// CHECK: getelementptr inbounds i8, ptr addrspace(2) {{.*}}, i{{16|32}} 2
// CHECK: getelementptr inbounds i8, ptr addrspace(2) {{.*}}, i{{16|32}} 2
