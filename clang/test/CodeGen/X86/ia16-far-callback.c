// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=small -O0 -emit-llvm -o - %s | FileCheck %s --check-prefix=IR
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=small -Oz -S -o - %s | FileCheck %s --check-prefix=ASM

#include <ia16intrin.h>

[[clang::ia16_far, clang::ia16_loadds, clang::ia16_saveregs]]
void callback(void) {
  ia16_saved_registers_ptr_t regs = ia16_interrupt_registers();
  regs->es = 0x1234;
  regs->di = 0x5678;
}

[[clang::ia16_far, clang::ia16_saveregs]] void inherited_callback(void);
void inherited_callback(void) {}

[[clang::ia16_far]] void ordinary_decl_attr(void) {}

typedef void far_function_type(void) __attribute__((ia16_far));
far_function_type *far_function_pointer = ordinary_decl_attr;

// IR-DAG: @far_function_pointer ={{.*}} global ptr addrspace(6) @ordinary_decl_attr
// IR-NOT: x86_intrcc void @callback
// IR-LABEL: define dso_local x86_ia16_far_callbackcc void @callback() addrspace(6)
// IR: call addrspace(1) ptr addrspace(2) @llvm.frameaddress.p2(i32 0)
// IR: getelementptr i8, ptr addrspace(2) {{.*}}, i16 -16
// IR: ret void

// ASM-LABEL: callback:
// ASM: pushw %bp
// ASM: movw %sp, %bp
// ASM: pushw %di
// ASM-NEXT: pushw %si
// ASM-NEXT: pushw %bx
// ASM-NEXT: pushw %dx
// ASM-NEXT: pushw %cx
// ASM-NEXT: pushw %ax
// ASM-NEXT: pushw %ds
// ASM-NEXT: pushw %es
// ASM-NEXT: pushw %cs
// ASM-NEXT: popw %ds
// ASM: movw $4660, {{(%ss:)?-16\(%bp\)|%ss:-16\(%bx\)}}
// ASM: movw $22136, {{(%ss:)?-2\(%bp\)|%ss:-2\(%bx\)}}
// ASM-NEXT: popw %es
// ASM-NEXT: popw %ds
// ASM-NEXT: popw %ax
// ASM-NEXT: popw %cx
// ASM-NEXT: popw %dx
// ASM-NEXT: popw %bx
// ASM-NEXT: popw %si
// ASM-NEXT: popw %di
// ASM-NEXT: popw %bp
// ASM-NEXT: lretw
// ASM-NOT: iretw

// IR-LABEL: define dso_local x86_ia16_far_callbackcc void @inherited_callback() addrspace(6)
// IR: ret void

// IR-LABEL: define{{.*}} @ordinary_decl_attr() addrspace(6)
// IR-NOT: "ia16-far-callback"
// IR: ret void
// IR: attributes #{{[0-9]+}} = { {{.*}}"ia16-far-callback"{{.*}}"ia16-loadds"
