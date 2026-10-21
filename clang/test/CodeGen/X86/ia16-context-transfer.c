// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -mmemory-model=tiny -std=gnu23 -O0 -emit-llvm -o - %s | FileCheck %s --check-prefix=IR
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=tiny -std=gnu23 -O0 -S %s -o - | FileCheck %s --check-prefix=ASM
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=tiny -std=gnu23 -O2 -S %s -o - | FileCheck %s --check-prefix=ASM
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=tiny -std=gnu23 -Oz -S %s -o - | FileCheck %s --check-prefix=ASM
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=tiny -std=gnu23 -Oz -S %s -o - | FileCheck %s --check-prefix=FLAGS

#include <ia16intrin.h>

// A constant compound literal keeps CS:IP and FLAGS available to the direct
// literal-target form even at -O0.
void direct(void) {
  ia16_context_transfer(((ia16_context_t){
      .ax = 0x1111, .bx = 0x2222, .cx = 0x3333, .dx = 0x4444,
      .si = 0x5555, .di = 0x6666, .bp = 0x7777, .ds = 0x8888,
      .es = 0x9999, .ss = 0x1000, .sp = 0xff00, .cs = 0x1234,
      .ip = 0x5678, .flags = IA16_FLAGS_DEFAULT}));
}

// A caller-provided value is copied into a private SS record before the
// non-returning generic IRET transfer.
void dynamic(ia16_context_t context) { ia16_context_transfer(context); }

// The writable FLAGS request is IF alone. A dynamic CS forces the IRET form;
// later processors must not inherit the 8086 read-as-one bits as NT or IOPL.
[[noreturn]] void if_only(unsigned short seg) {
  ia16_context_t out = {0};
  out.cs = seg;
  out.ds = seg;
  out.es = seg;
  out.ss = seg;
  out.sp = 0xfff0;
  out.flags = IA16_FLAGS_IF;
  ia16_context_transfer(out);
}

// IR-LABEL: define{{.*}} void @direct
// IR: alloca [14 x i16], align 2, addrspace(2)
// IR: store i16 {{.*}}, ptr addrspace(2) {{.*}}
// IR: call addrspace(1) void @llvm.x86.ia16.context.transfer.direct(ptr addrspace(2) {{.*}}, i16 22136, i16 4660, i16 2)
// IR-NEXT: unreachable
// IR-LABEL: define{{.*}} void @dynamic
// IR: alloca [14 x i16], align 2, addrspace(2)
// IR: and i16 {{%.*}}, 4053
// IR-NEXT: or i16 {{%.*}}, 2
// IR: call addrspace(1) void @llvm.x86.ia16.context.transfer(ptr addrspace(2)
// IR-NOT: @llvm.x86.ia16.context.transfer.direct
// IR: unreachable
// IR-LABEL: define{{.*}} void @if_only
// IR: and i16 {{%.*}}, 4053
// IR: or i16 {{%.*}}, 2
// IR: call addrspace(1) void @llvm.x86.ia16.context.transfer(ptr addrspace(2)

// A complete context transfer must consume the current frame before restoring
// destination registers. An ordinary callee-save epilogue would clobber BX.
// The transfer's own POP BX follows the SS:SP switch, outside these windows.
// ASM-LABEL: direct:
// ASM: leaw{{.*}}%bx
// ASM-NOT: popw %bx
// ASM: movw %bx, %si
// ASM: movw{{.*}}%ss
// ASM: movw{{.*}}%es
// ASM: cli
// ASM-NEXT: movw %dx, %ss
// ASM-NEXT: movw %bx, %sp
// ASM: popfw
// ASM: ljmpw
// ASM-LABEL: dynamic:
// ASM: leaw{{.*}}%bx
// ASM-NOT: popw %bx
// ASM: movw %bx, %si
// ASM: cli
// ASM-NEXT: movw %dx, %ss
// ASM-NEXT: movw %bx, %sp
// ASM: iretw
// FLAGS-LABEL: direct:
// FLAGS: movw $2, %ss:
// FLAGS-NOT: 0xF002
// FLAGS: popfw
// FLAGS-LABEL: if_only:
// FLAGS: movw $514, -{{[0-9]+}}(%bp){{.*}}0x202
// FLAGS-NOT: 0xF202
// FLAGS: iretw
