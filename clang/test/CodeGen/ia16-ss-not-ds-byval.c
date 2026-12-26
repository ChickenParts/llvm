// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -mia16-ss-not-ds -std=gnu23 -ffreestanding -fno-stack-protector -Wno-return-stack-address -O0 -S -emit-llvm %s -o - | FileCheck %s --check-prefix=IR
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -mia16-ss-not-ds -std=gnu23 -ffreestanding -fno-stack-protector -Wno-return-stack-address -fomit-frame-pointer -Os -S %s -o - | FileCheck %s --check-prefix=REGPRESSURE
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -mia16-ss-not-ds -std=gnu23 -ffreestanding -fno-stack-protector -Wno-return-stack-address -fwatcom-compat -DTEST_WATCALL -O0 -S -emit-llvm %s -o - | FileCheck %s --check-prefix=WAT
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=tiny -mia16-ss-not-ds -std=gnu23 -ffreestanding -fno-stack-protector -Wno-return-stack-address -O0 -S -emit-llvm %s -o - | FileCheck %s --check-prefix=MODEL
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -mia16-ss-not-ds -std=gnu23 -ffreestanding -fno-stack-protector -Wno-return-stack-address -O0 -S -emit-llvm %s -o - | FileCheck %s --check-prefix=MODEL
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=medium -mia16-ss-not-ds -std=gnu23 -ffreestanding -fno-stack-protector -Wno-return-stack-address -O0 -S -emit-llvm %s -o - | FileCheck %s --check-prefix=MODEL
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=compact -mia16-ss-not-ds -std=gnu23 -ffreestanding -fno-stack-protector -Wno-return-stack-address -O0 -S -emit-llvm %s -o - | FileCheck %s --check-prefix=MODEL
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=large -mia16-ss-not-ds -std=gnu23 -ffreestanding -fno-stack-protector -Wno-return-stack-address -O0 -S -emit-llvm %s -o - | FileCheck %s --check-prefix=MODEL
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -std=gnu23 -ffreestanding -fno-stack-protector -Wno-return-stack-address -O0 -S -emit-llvm %s -o - | FileCheck %s --check-prefix=DEFAULT
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -mia16-ss-not-ds -std=gnu23 -ffreestanding -fno-stack-protector -Wno-return-stack-address -DTEST_ESCAPE=1 -c %s -o /dev/null -Xclang -verify
// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -mia16-ss-not-ds -std=gnu23 -ffreestanding -fno-stack-protector -Wno-return-stack-address -DTEST_ESCAPE=2 -c %s -o /dev/null -Xclang -verify

typedef unsigned short u16;
struct words { u16 w[8]; };
union word_array { u16 w[8]; };
typedef struct words __seg_ss *ss_words_ptr;
typedef struct words __far *far_words_ptr;

u16 sum(struct words p) {
  u16 total = 0;
  for (u16 i = 0; i < 8; ++i)
    total += p.w[i];
  return total;
}

u16 indexed(struct words p, u16 i) { return p.w[i]; }
void set_indexed(volatile struct words p, u16 i, u16 value) {
  p.w[i] = value;
}
u16 union_indexed(union word_array p, u16 i) { return p.w[i]; }

void copy_parameter(struct words p, ss_words_ptr out) { *out = p; }
ss_words_ptr parameter_address_ss(struct words p) { return (ss_words_ptr)&p; }
far_words_ptr parameter_address_far(struct words p) { return (far_words_ptr)&p; }

[[clang::ia16_far]] u16 far_sum(struct words p) {
  return p.w[3] + p.w[7];
}

#ifdef TEST_WATCALL
u16 __watcall wat_sum(struct words p) { return p.w[3] + p.w[7]; }
#endif

#if TEST_ESCAPE == 1
extern void take_near(struct words *);
void reject_local_address(void) {
  struct words local;
  take_near(&local); // expected-error {{address of an SS local cannot convert to a generic near pointer when SS and DS differ; use __seg_ss or a far pointer}}
}
#elif TEST_ESCAPE == 2
extern void take_near(struct words *);
void reject_parameter_address(struct words p) {
  take_near(&p); // expected-error {{address of an SS local cannot convert to a generic near pointer when SS and DS differ; use __seg_ss or a far pointer}}
}
#endif

// IR-LABEL: define{{.*}} @sum(ptr addrspace(2){{.*}}byval(%struct.words){{.*}} %p)
// IR-NOT: addrspacecast ptr addrspace(2) %p to ptr
// IR: getelementptr{{.*}}ptr addrspace(2) %p
// IR: load i16, ptr addrspace(2)
// IR-LABEL: define{{.*}} @indexed(ptr addrspace(2){{.*}}byval(%struct.words){{.*}} %p
// IR-NOT: addrspacecast ptr addrspace(2) %p to ptr
// IR: getelementptr{{.*}}ptr addrspace(2) %p
// IR: load i16, ptr addrspace(2)
// IR-LABEL: define{{.*}} @set_indexed(ptr addrspace(2){{.*}}byval(%struct.words){{.*}} %p
// IR-NOT: addrspacecast ptr addrspace(2) %p to ptr
// IR: store volatile i16 {{.*}}, ptr addrspace(2)
// IR-LABEL: define{{.*}} @union_indexed(ptr addrspace(2){{.*}}byval(%union.word_array){{.*}} %p
// IR-NOT: addrspacecast ptr addrspace(2) %p to ptr
// IR: getelementptr{{.*}}ptr addrspace(2) %p
// IR: load i16, ptr addrspace(2)
// IR-LABEL: define{{.*}} @copy_parameter(ptr addrspace(2){{.*}}byval(%struct.words){{.*}} %p, ptr addrspace(2)
// IR-NOT: addrspacecast ptr addrspace(2) %p to ptr
// IR: call addrspace(1) void @llvm.memcpy.p2.p2.i16({{.*}}ptr addrspace(2) align 2 %p
// IR-LABEL: define{{.*}} @parameter_address_ss(ptr addrspace(2){{.*}}byval(%struct.words){{.*}} %p)
// IR-NOT: addrspacecast ptr addrspace(2) %p to ptr
// IR: ret ptr addrspace(2) %p
// IR-LABEL: define{{.*}} @parameter_address_far(ptr addrspace(2){{.*}}byval(%struct.words){{.*}} %p)
// IR-NOT: addrspacecast ptr addrspace(2) %p to ptr
// IR: addrspacecast ptr addrspace(2) %p to ptr addrspace(3)
// IR-LABEL: define{{.*}} @far_sum(ptr addrspace(2){{.*}}byval(%struct.words){{.*}} %p) addrspace(6)
// IR-NOT: addrspacecast ptr addrspace(2) %p to ptr
// IR: load i16, ptr addrspace(2)

// WAT-LABEL: define{{.*}} x86_watcallcc i16 @wat_sum_{{.*}}(ptr addrspace(2){{.*}}byval(%struct.words){{.*}} %p)
// WAT-NOT: addrspacecast ptr addrspace(2) %p to ptr
// WAT: load i16, ptr addrspace(2)

// MODEL-LABEL: define{{.*}} @sum(ptr addrspace(2){{.*}}byval(%struct.words){{.*}} %p)
// MODEL-NOT: addrspacecast ptr addrspace(2) %p to ptr
// MODEL: load i16, ptr addrspace(2)

// DEFAULT-LABEL: define{{.*}} @sum(ptr addrspace(2){{.*}}byval(%struct.words){{.*}} %p)
// DEFAULT: addrspacecast ptr addrspace(2) %p to ptr
// DEFAULT: load i16, ptr %
// DEFAULT-LABEL: define{{.*}} @union_indexed(ptr addrspace(2){{.*}}byval(%union.word_array){{.*}} %p
// DEFAULT: addrspacecast ptr addrspace(2) %p to ptr
// DEFAULT: load i16, ptr %

// REGPRESSURE-LABEL: sum:
// REGPRESSURE: addw{{.*}}%ss:{{[0-9]+}}(%bx), %ax
