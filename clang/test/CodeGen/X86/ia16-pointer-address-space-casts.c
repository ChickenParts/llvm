// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mrelocation-model static -mmemory-model=small -Oz -ffreestanding -emit-llvm -o - %s | FileCheck %s --check-prefix=IR
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mrelocation-model static -mmemory-model=small -Oz -ffreestanding -mllvm -verify-machineinstrs -S -o - %s | FileCheck %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 80386 -mrelocation-model static -mmemory-model=small -Oz -ffreestanding -mllvm -verify-machineinstrs -S -o - %s | FileCheck %s

typedef const char __attribute__((address_space(2))) *ss_cstr_ptr_t;
typedef const char __far *far_cstr_ptr_t;
typedef const char __attribute__((address_space(4))) *huge_cstr_ptr_t;
typedef void (__near *near_code_ptr_t)(void);
typedef void (__far *far_code_ptr_t)(void);

void near_function(void) {}
[[clang::ia16_far]] void far_function(void) {}

unsigned long promote_ss(ss_cstr_ptr_t p) {
  return (unsigned long)(far_cstr_ptr_t)p;
}

unsigned long promote_ds(const char *p) {
  return (unsigned long)(far_cstr_ptr_t)p;
}

unsigned long promote_ss_huge(ss_cstr_ptr_t p) {
  return (unsigned long)(huge_cstr_ptr_t)p;
}

unsigned long promote_ds_huge(const char *p) {
  return (unsigned long)(huge_cstr_ptr_t)p;
}

unsigned long promote_code(near_code_ptr_t p) {
  return (unsigned long)(far_code_ptr_t)p;
}

// Small-model function addresses are AS1; explicit near-code pointers are
// AS5. Both must pair their offset with CS when converted to far data.
unsigned long promote_near_code_symbol(void) {
  return (unsigned long)(void __far *)near_function;
}

unsigned long promote_near_code(near_code_ptr_t p) {
  return (unsigned long)(void __far *)p;
}

// A far function address already carries a link-time segment relocation.
unsigned long promote_far_code_symbol(void) {
  return (unsigned long)(void __far *)far_function;
}

// The front end must preserve the source address space for target lowering.
// IR-LABEL: define dso_local i32 @promote_ss(ptr addrspace(2)
// IR: addrspacecast ptr addrspace(2) {{.*}} to ptr addrspace(3)
// IR-LABEL: define dso_local i32 @promote_ds(ptr
// IR: addrspacecast ptr {{.*}} to ptr addrspace(3)
// IR-LABEL: define dso_local i32 @promote_ss_huge(ptr addrspace(2)
// IR: addrspacecast ptr addrspace(2) {{.*}} to ptr addrspace(4)
// IR-LABEL: define dso_local i32 @promote_ds_huge(ptr
// IR: addrspacecast ptr {{.*}} to ptr addrspace(4)
// IR-LABEL: define dso_local i32 @promote_code(ptr addrspace(5)
// IR: addrspacecast ptr addrspace(5) {{.*}} to ptr addrspace(6)
// IR-LABEL: define dso_local i32 @promote_near_code_symbol()
// IR: addrspacecast (ptr addrspace(1) @near_function to ptr addrspace(3))
// IR-LABEL: define dso_local i32 @promote_near_code(ptr addrspace(5)
// IR: addrspacecast ptr addrspace(5) {{.*}} to ptr addrspace(3)
// IR-LABEL: define dso_local i32 @promote_far_code_symbol()
// IR: addrspacecast (ptr addrspace(6) @far_function to ptr addrspace(3))

// AS2 is the explicit near-stack address space: promote through SS. Ordinary
// default-data promotion continues to use DS. Huge promotion shares the
// segment synthesis path and must also preserve its SS source.
// CHECK-LABEL: promote_ss:
// CHECK: movw %ss,
// CHECK-LABEL: promote_ds:
// CHECK: movw %ds,
// CHECK-LABEL: promote_ss_huge:
// CHECK: movw %ss,
// CHECK-LABEL: promote_ds_huge:
// CHECK: movw %ds,
// CHECK-LABEL: promote_code:
// CHECK: movw %cs,
// CHECK-LABEL: promote_near_code_symbol:
// CHECK: movw %cs,
// CHECK-LABEL: promote_near_code:
// CHECK: movw %cs,
// CHECK-LABEL: promote_far_code_symbol:
// CHECK: movw ${{.*}}@SEG16, %dx
