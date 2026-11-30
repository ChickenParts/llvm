// RUN: %clang_cc1 -triple i386-unknown-none-elf -target-feature -x87 -target-feature -mmx -target-feature -sse -std=c2x -emit-llvm -o - %s | FileCheck %s
// RUN: %clang_cc1 -triple i386-unknown-none-elf -target-feature -x87 -target-feature -mmx -target-feature -sse -O2 -std=c2x -emit-llvm -o - %s | FileCheck %s --check-prefix=OPT
// RUN: %clang_cc1 -triple i386-unknown-none-elf -target-feature -x87 -target-feature -mmx -target-feature -sse -std=c2x -emit-llvm -o - %s | FileCheck %s --check-prefix=ORDINARY

typedef unsigned int u32;

struct interrupt_frame {
  u32 eip;
  u32 cs;
  u32 eflags;
};

[[gnu::interrupt, clang::x86_interrupt_gprs]]
void handler(struct interrupt_frame *frame) {
  u32 *gprs = (u32 *)__builtin_x86_interrupt_gprs();
  gprs[7] = 0x12345678u;
  frame->eflags &= ~1u;
}

[[gnu::interrupt]]
void ordinary(struct interrupt_frame *frame) {
  frame->eflags = 0;
}

// CHECK: define dso_local x86_intrcc void @handler(ptr noundef byref(%struct.interrupt_frame) %frame)
// CHECK: call ptr @llvm.frameaddress.p0(i32 0)
// CHECK: getelementptr{{( inbounds)?}} i8, ptr {{.*}}, i32 4
// CHECK: attributes #[[ATTR:[0-9]+]] = {{{.*}}"x86-interrupt-gprs"{{.*}}}

// The explicit gate modifier makes frame point at the writable hardware
// frame. Keep its EFLAGS update observable through optimization.
// OPT-LABEL: define dso_local x86_intrcc void @handler(ptr noundef byref(%struct.interrupt_frame) %frame)
// OPT: getelementptr inbounds nuw %struct.interrupt_frame, ptr %frame, i32 0, i32 2
// OPT: load i32, ptr
// OPT: and i32 {{.*}}, -2
// OPT: store i32 {{.*}}, ptr {{.*}}, align 4
// ORDINARY: define dso_local x86_intrcc void @ordinary(ptr noundef byval(%struct.interrupt_frame) %frame)
