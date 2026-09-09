// RUN: %clang -target ia16-none-elf -mmemory-model=tiny -O0 -S -emit-llvm %s -o - | FileCheck %s
// RUN: %clang -target ia16-none-elf -mmemory-model=tiny -O0 -c %s -o /dev/null
// RUN: %clang -target ia16-none-elf -mmemory-model=small -O0 -S -emit-llvm %s -o - | FileCheck %s
// RUN: %clang -target ia16-none-elf -mmemory-model=small -O0 -c %s -o /dev/null
// RUN: %clang -target ia16-none-elf -mmemory-model=medium -O0 -S -emit-llvm %s -o - | FileCheck %s
// RUN: %clang -target ia16-none-elf -mmemory-model=medium -O0 -c %s -o /dev/null
// RUN: %clang -target ia16-none-elf -mmemory-model=compact -O0 -S -emit-llvm %s -o - | FileCheck %s
// RUN: %clang -target ia16-none-elf -mmemory-model=compact -O0 -c %s -o /dev/null
// RUN: %clang -target ia16-none-elf -mmemory-model=large -O0 -S -emit-llvm %s -o - | FileCheck %s
// RUN: %clang -target ia16-none-elf -mmemory-model=large -O0 -c %s -o /dev/null

// The cursor always addresses SS; its storage can be a far global.
// CHECK: @saved = {{.*}}global ptr addrspace(2) null
// CHECK-LABEL: define {{.*}}@sum(
// CHECK: call {{.*}}@llvm.va_start.p2(ptr addrspace(2)
// CHECK: load ptr addrspace(2)
// CHECK: getelementptr inbounds i8, ptr addrspace(2) {{.*}}, i{{16|32}} 2
// CHECK: load i16, ptr addrspace(2)
// CHECK: getelementptr inbounds i8, ptr addrspace(2) {{.*}}, i{{16|32}} 4
// CHECK: load i32, ptr addrspace(2)
// CHECK-LABEL: define {{.*}}@global(
// CHECK: call {{.*}}@llvm.va_start.p2(ptr addrspace(2)
// CHECK: store ptr addrspace(2) {{.*}}, ptr{{( addrspace\(3\))?}} @saved
// CHECK: load ptr addrspace(2), ptr{{( addrspace\(3\))?}} @saved
// CHECK: load i16, ptr addrspace(2)

_Static_assert(sizeof(__builtin_va_list) == 2, "SS cursor");
__builtin_va_list saved;
int sum(int count, ...) {
  __builtin_va_list ap, copy;
  __builtin_va_start(ap, count);
  __builtin_va_copy(copy, ap);
  int x = __builtin_va_arg(copy, int);
  long y = __builtin_va_arg(copy, long);
  __builtin_va_end(copy);
  __builtin_va_end(ap);
  return x + y;
}
int global(int count, ...) {
  __builtin_va_start(saved, count);
  int x = __builtin_va_arg(saved, int);
  __builtin_va_end(saved);
  return x;
}
