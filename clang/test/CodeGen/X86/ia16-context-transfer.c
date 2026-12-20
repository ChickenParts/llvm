// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -mmemory-model=tiny -std=gnu23 -O0 -emit-llvm -o - %s | FileCheck %s --check-prefix=IR
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=tiny -std=gnu23 -O0 -S %s -o - | FileCheck %s --check-prefix=ASM
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=tiny -std=gnu23 -O2 -S %s -o - | FileCheck %s --check-prefix=ASM
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=tiny -std=gnu23 -Oz -S %s -o - | FileCheck %s --check-prefix=ASM
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=tiny -std=gnu23 -Oz -S %s -o - | FileCheck %s --check-prefix=FLAGS
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=tiny -std=gnu23 -O0 -S %s -o - | FileCheck %s --check-prefix=FAST
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=tiny -std=gnu23 -Oz -S %s -o - | FileCheck %s --check-prefix=FAST
// RUN: %clang -target ia16-none-elf -march=8086 -mmemory-model=small -std=gnu23 -Oz -mllvm -verify-machineinstrs -S %s -o - | FileCheck %s --check-prefix=SIZE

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

// The bootsector profile needs the constant path even without optimization.
[[noreturn]] void boot_context_direct(void) {
  __builtin_ia16_context_transfer(0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                                  0x7c00, 0x0070, 0, IA16_FLAGS_IF);
}

[[noreturn]] void boot_context_macro(void) {
  ia16_context_transfer(
      (ia16_context_t){.sp = 0x7c00, .cs = 0x0070, .flags = IA16_FLAGS_IF});
}

// An odd, wrapping SP is still a valid 16-bit stack offset. The direct path
// stages its words below SP and leaves the final offset exact.
[[noreturn]] void odd_context(void) {
  ia16_context_transfer((ia16_context_t){.sp = 3,
                                          .ss = 0x1000,
                                          .cs = 0x0070,
                                          .ip = 0x1234,
                                          .flags = IA16_FLAGS_IF |
                                                   IA16_FLAGS_DF});
}

// The constant path shares generic normalization: reserved high bits clear,
// while CF, SF, IF, DF and OF survive into the FLAGS word at SP-2.
[[noreturn]] void flags_context(void) {
  ia16_context_transfer((ia16_context_t){.sp = 0x7c00,
                                          .cs = 0x0070,
                                          .ip = 0x1234,
                                          .flags = 0xfe85});
}

[[noreturn]] void dynamic_flags_context(unsigned short cs) {
  ia16_context_transfer((ia16_context_t){.sp = 0x7c00,
                                          .cs = cs,
                                          .ip = 0x1234,
                                          .flags = 0xfe85});
}

// A target FLAGS value with TF must retain the generic IRET path.
[[noreturn]] void trap_context(void) {
  ia16_context_transfer((ia16_context_t){.sp = 0x7c00,
                                          .cs = 0x0070,
                                          .flags = IA16_FLAGS_TF});
}

// A caller-provided value is copied into a private SS record before the
// non-returning generic IRET transfer.
void dynamic(ia16_context_t context) { ia16_context_transfer(context); }

static unsigned short next_word(void) {
  static unsigned short value;
  return ++value;
}

[[noreturn]] void side_effect_macro(void) {
  ia16_context_transfer((ia16_context_t){.dx = next_word(),
                                          .sp = 0x7c00,
                                          .cs = 0x0070,
                                          .flags = IA16_FLAGS_IF});
}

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

extern ia16_context_t global_context;
[[noreturn]] void global_transfer(void) {
  ia16_context_transfer(global_context);
}

// The scalar builtin remains usable independently of the value macro.
[[noreturn]] void scalar_transfer(unsigned short sp, unsigned short flags) {
  __builtin_ia16_context_transfer(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, sp, 0, 0,
                                  flags);
}

// IR-LABEL: define{{.*}} void @direct
// IR-NOT: asm
// IR: call addrspace(1) void @llvm.x86.ia16.context.transfer.immediate(
// IR-NEXT: unreachable
// IR-LABEL: define{{.*}} void @dynamic_flags_context
// IR: %__ia16_context_value__ = alloca %struct.ia16_context, align 2, addrspace(2)
// IR: call addrspace(1) void @llvm.x86.ia16.context.transfer(ptr addrspace(2)
// IR-LABEL: define{{.*}} void @dynamic
// IR: %__ia16_context_value__ = alloca %struct.ia16_context, align 2, addrspace(2)
// IR: call addrspace(1) void @llvm.x86.ia16.context.transfer(ptr addrspace(2)
// IR-NOT: @llvm.x86.ia16.context.transfer.direct
// IR: unreachable
// IR-LABEL: define{{.*}} void @side_effect_macro
// IR-COUNT-1: call addrspace(1) i16 @next_word()
// IR-NOT: call addrspace(1) i16 @next_word()
// IR: call addrspace(1) void @llvm.x86.ia16.context.transfer(ptr addrspace(2)
// IR-LABEL: define{{.*}} void @if_only
// IR: call addrspace(1) void @llvm.x86.ia16.context.transfer(ptr addrspace(2)

// FAST-LABEL: direct:
// FAST: rep{{.*}}stosw
// FAST: movw $4369, %es:-20(%di)
// FAST: movw $8738, %es:-18(%di)
// FAST: movw $13107, %es:-16(%di)
// FAST: movw $17476, %es:-14(%di)
// FAST: movw $21845, %es:-12(%di)
// FAST: movw $26214, %es:-10(%di)
// FAST: movw $30583, %es:-8(%di)
// FAST: movw $34952, %es:-6(%di)
// FAST: movw $39321, %es:-4(%di)
// FAST: movw $2, %es:-2(%di)
// FAST-NOT: %es:6(%di)
// FAST: movw %dx, %ss
// FAST-NEXT: movw %di, %sp
// FAST: popfw
// FAST-NOT: sti
// FAST: ljmpw $4660, $22136

// The all-zero register context still captures/restores the complete state,
// but needs no private 28-byte source record.
// FAST-LABEL: boot_context_direct:
// FAST: rep{{.*}}stosw
// FAST: movw %dx, %ss
// FAST-NEXT: movw %di, %sp
// FAST: popfw
// FAST-NEXT: sti
// FAST-NEXT: ljmpw $112, $0
// FAST-LABEL: boot_context_macro:
// FAST: rep{{.*}}stosw
// FAST: movw %dx, %ss
// FAST-NEXT: movw %di, %sp
// FAST: popfw
// FAST-NEXT: sti
// FAST-NEXT: ljmpw $112, $0

// FAST-LABEL: odd_context:
// FAST: movw $3, %di
// FAST-NEXT: subw $20, %di
// FAST: rep{{.*}}stosw
// FAST: movw %dx, %ss
// FAST-NEXT: movw %di, %sp
// FAST: popfw
// FAST-NEXT: sti
// FAST-NEXT: ljmpw $112, $4660

// FLAGS above SP are preserved: every initialization store remains in the
// twenty-byte record, with the normalized FLAGS word in the final slot.
// FAST-LABEL: flags_context:
// FAST: rep{{.*}}stosw
// IF is enabled with STI after POPF, so the stored image carries it clear.
// FAST: movw $3207, %es:-2(%di)
// FAST-NOT: %es:6(%di)
// FAST: movw %dx, %ss
// FAST-NEXT: movw %di, %sp
// FAST: popfw
// FAST-NEXT: sti
// FAST-NEXT: ljmpw $112, $4660

// Dynamic CS uses IRET but normalizes the same requested FLAGS value.
// Initializing the source record may use REP; the transfer itself must not
// use the direct path's destination-register fill after disabling interrupts.
// FAST-LABEL: dynamic_flags_context:
// FAST: cli
// FAST-NOT: rep{{.*}}stosw
// FAST: iretw
// FAST-NOT: ljmpw

// FAST-LABEL: trap_context:
// FAST: cli
// FAST-NOT: rep{{.*}}stosw
// FAST: iretw
// FAST-NOT: ljmpw

// A complete context transfer must consume the current frame before restoring
// destination registers. An ordinary callee-save epilogue would clobber BX.
// The transfer's own POP BX follows the SS:SP switch, outside these windows.
// ASM-LABEL: direct:
// ASM: cli
// ASM: rep{{.*}}stosw
// ASM: movw %dx, %ss
// ASM-NEXT: movw %di, %sp
// ASM: popfw
// ASM: ljmpw
// ASM-LABEL: dynamic:
// ASM: cli
// ASM: rep{{.*}}movsw
// ASM: andw $4053, %ax
// ASM: movw %dx, %ss
// ASM-NEXT: movw %bx, %sp
// ASM: iretw
// FLAGS-LABEL: direct:
// FLAGS: movw $2, %es:-2(%di)
// FLAGS-NOT: 0xF002
// FLAGS: popfw
// FLAGS-LABEL: if_only:
// FLAGS: andw $4053, %ax
// FLAGS: orw $2, %ax
// FLAGS: iretw

// The global snapshot is copied exactly once, then the first nine
// words are copied to the destination in one counted move.
// SIZE-LABEL: global_transfer:
// SIZE: movw $14, %cx
// SIZE: rep{{.*}}movsw
// SIZE: cli
// SIZE: movw $9, %cx
// SIZE: rep{{.*}}movsw
// SIZE: andw $4053, %ax
// SIZE: orw $2, %ax
// SIZE: movw %dx, %ss
// SIZE-NEXT: movw %bx, %sp
// SIZE: iretw
// SIZE-LABEL: scalar_transfer:
// SIZE: cli
// SIZE: movw $9, %cx
// SIZE: rep{{.*}}movsw
// SIZE: iretw
