// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -mia16-ss-not-ds -std=gnu23 -ffreestanding -fno-stack-protector -O0 -S %s -o - | FileCheck %s --check-prefix=O0
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -mia16-ss-not-ds -std=gnu23 -ffreestanding -fno-stack-protector -O2 -S %s -o - | FileCheck %s --check-prefix=O2
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -mia16-ss-not-ds -std=gnu23 -ffreestanding -fno-stack-protector -O0 -S -emit-llvm %s -o - | FileCheck %s --check-prefix=IR

typedef unsigned char u8;
typedef u8 __seg_ss *ss_u8_ptr;
typedef u8 __far *far_u8_ptr;

volatile u8 observed;

u8 read_materialized_ss_pointer(void) {
  volatile u8 local = 0x42;
  ss_u8_ptr volatile p = (ss_u8_ptr)&local;
  observed = *p;
  return observed;
}

void write_materialized_ss_pointer(u8 value) {
  volatile u8 local = 0;
  ss_u8_ptr volatile p = (ss_u8_ptr)&local;
  *p = value;
  observed = local;
}

extern void take_far_pointer(far_u8_ptr);

void pass_far_pointer(void) {
  volatile u8 local = 0x42;
  take_far_pointer((far_u8_ptr)&local);
}

// O0-LABEL: read_materialized_ss_pointer:
// O0: movb %ss:(
// O0-NOT: movb (
// O0: retw
// O0-LABEL: write_materialized_ss_pointer:
// O0: movb {{.*}}, %ss:(
// O0-NOT: movb {{.*}}, (
// O0: retw
// O0-LABEL: pass_far_pointer:
// O0: callw take_far_pointer
// O0: retw

// O2-LABEL: read_materialized_ss_pointer:
// O2: movb %ss:(
// O2-NOT: movb (
// O2: retw
// O2-LABEL: write_materialized_ss_pointer:
// O2: movb {{.*}}, %ss:(
// O2-NOT: movb {{.*}}, (
// O2: retw
// O2-LABEL: pass_far_pointer:
// O2: callw take_far_pointer
// O2: retw

// IR: define{{.*}} @read_materialized_ss_pointer()
// IR-SAME: #{{[0-9]+}}
// IR: define{{.*}} @write_materialized_ss_pointer(i8
// IR-SAME: #{{[0-9]+}}
// IR-NOT: addrspacecast ptr addrspace(2) %value.addr to ptr
// IR: store i8 %value, ptr addrspace(2) %value.addr
// IR-LABEL: define{{.*}} @pass_far_pointer()
// IR: addrspacecast ptr addrspace(2) {{.*}} to ptr addrspace(3)
// IR: attributes #{{[0-9]+}} = {{.*}}"ia16-ss-not-ds"
// IR: !{{[0-9]+}} = !{i32 1, !"ia16-ss-not-ds", i32 1}
