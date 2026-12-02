// REQUIRES: x86-registered-target
// RUN: %clang -target i386-unknown-none-elf -march=i386 -std=c23 -ffreestanding \
// RUN:   -fno-stack-protector -fno-asynchronous-unwind-tables -mgeneral-regs-only -O0 -S \
// RUN:   -o - %s | FileCheck %s --check-prefix=O0
// RUN: %clang -target i386-unknown-none-elf -march=i386 -std=c23 -ffreestanding \
// RUN:   -fno-stack-protector -fno-asynchronous-unwind-tables -mgeneral-regs-only -O2 -S \
// RUN:   -o - %s | FileCheck %s --check-prefix=OPT
// RUN: %clang -target i386-unknown-none-elf -march=i386 -std=c23 -ffreestanding \
// RUN:   -fno-stack-protector -fno-asynchronous-unwind-tables -mgeneral-regs-only -Oz -S \
// RUN:   -o - %s | FileCheck %s --check-prefix=OPT
// RUN: not %clang -target i386-unknown-none-elf -march=i386 -std=c23 -ffreestanding \
// RUN:   -funwind-tables -S -o /dev/null %s 2>&1 \
// RUN:   | FileCheck %s --check-prefix=UNWIND

typedef unsigned u32;
volatile u32 observed;
typedef volatile u32 __attribute__((address_space(258))) *ss_u32_ptr;

__attribute__((noinline)) static u32 near_helper(u32 value) {
  return value ^ 0x12345678u;
}

[[clang::x86_far_handler32]] void handler(void) {
  ss_u32_ptr frame = (ss_u32_ptr)__builtin_frame_address(0);
  observed = near_helper(frame[4]);
  frame[6] &= ~0x100u;
}

void *handler_address = (void *)&handler;

// The normal frame pointer is the stable anchor: saved EBP at +0, far EIP at
// +4, the padded CS slot at +8, and the following saved exception image at
// +12. The ordinary C body may call near helpers but returns through LRETL.
// O0-LABEL: handler:
// O0: pushl %ebp
// O0: movl %esp, %ebp
// O0: andl $
// O0: %ss:
// O0: calll near_helper
// O0: popl %ebp
// O0: lretl
// OPT-LABEL: handler:
// OPT: pushl %ebp
// OPT: movl %esp, %ebp
// OPT: andl $
// OPT: %ss:
// OPT: calll near_helper
// OPT: popl %ebp
// OPT: lretl
// OPT-NOT: retl
// OPT: .size handler,
// UNWIND: error: x86 far-handler function requires unwind tables disabled
