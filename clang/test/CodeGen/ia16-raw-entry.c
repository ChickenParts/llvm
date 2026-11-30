// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=small -std=c23 \
// RUN:   -Werror=unknown-attributes -emit-llvm -o - %s | FileCheck %s --check-prefix=IR
// RUN: %clang -target ia16-none-elf -march=8086 -std=c23 -O0 -S %s -o - | \
// RUN:   FileCheck %s --check-prefix=ASM

#include <ia16intrin.h>

extern unsigned char __stack_end[] __attribute__((aligned(2)));
extern unsigned char __entry_snapshot_scratch[28] __attribute__((aligned(2)));

typedef ia16_context_t snapshot_t;

// IR-LABEL: define{{.*}} void @com_entry(
// IR-SAME: ptr addrspace(2) noundef byval({{.*}}) align 2 %incoming
// IR-SAME: #[[RAWATTR:[0-9]+]]
// IR-LABEL: define{{.*}} void @no_capture_entry()
// IR-SAME: #[[COMPACTATTR:[0-9]+]]
// IR-DAG: attributes #[[RAWATTR]] = {{.*}}"disable-tail-calls"="true"{{.*}}"ia16-raw-entry"{{.*}}"ia16-raw-entry-data-segment"="1"{{.*}}"ia16-raw-entry-direction"="1"{{.*}}"ia16-raw-entry-interrupt"="1"{{.*}}"ia16-raw-entry-snapshot"="1"{{.*}}"ia16-raw-entry-snapshot-scratch"="__entry_snapshot_scratch"{{.*}}"ia16-raw-entry-stack-end"="__stack_end"{{.*}}"ia16-raw-entry-stack-segment"="1"
// IR-DAG: attributes #[[COMPACTATTR]] = { noinline noreturn nounwind optnone "disable-tail-calls"="true" "ia16-raw-entry" "ia16-raw-entry-data-segment"="1" "ia16-raw-entry-direction"="1" "ia16-raw-entry-interrupt"="0" "ia16-raw-entry-snapshot"="0" "ia16-raw-entry-stack-end"="__stack_end" "ia16-raw-entry-stack-segment"="1"{{.*}}
[[noreturn]] [[clang::ia16_raw_entry(__stack_end, 1, 1, 1, 1, 1,
                                      __entry_snapshot_scratch)]]
void com_entry(snapshot_t incoming) {
  (void)incoming.ax;
  for (;;) {
  }
}

[[noreturn]] [[clang::ia16_raw_entry(__stack_end, 1, 1, 0, 1, 1,
                                      __entry_snapshot_scratch)]]
void preserve_entry(snapshot_t incoming) {
  (void)incoming.ax;
  for (;;) {
  }
}

static __attribute__((noinline)) void use_local(volatile unsigned short *p) {
  *p = 0x2468;
}

[[noreturn]] [[clang::ia16_raw_entry(__stack_end, 1, 1, 1, 0,
                                      IA16_ENTRY_NO_CAPTURE)]]
void no_capture_entry(void) {
  volatile unsigned short local;
  use_local(&local);
  for (;;) {
  }
}

// The setup starts with a compiler-owned save of incoming BP and registers,
// then records the original state before changing SS:SP or the data segments.
// ASM-LABEL: com_entry:
// ASM: pushw %bp
// ASM-NEXT: movw %sp, %bp
// ASM: pushw %si
// ASM: pushw %ax
// ASM: pushw %bx
// ASM: pushw %cx
// ASM: pushw %dx
// ASM: pushw %di
// ASM: pushw %ds
// ASM: pushw %es
// ASM: pushw %ss
// ASM: pushfw
// ASM: movw $__entry_snapshot_scratch, %di
// ASM: movw %cs, %ax
// ASM: movw %ax, %es
// ASM: movw {{(%ss:)?}}-4(%bp), %ax
// ASM-NEXT: movw %ax, %es:(%di)
// ASM: movw {{(%ss:)?}}-6(%bp), %ax
// ASM-NEXT: movw %ax, %es:2(%di)
// ASM: movw {{(%ss:)?}}-8(%bp), %ax
// ASM-NEXT: movw %ax, %es:4(%di)
// ASM: movw {{(%ss:)?}}-10(%bp), %ax
// ASM-NEXT: movw %ax, %es:6(%di)
// ASM: movw {{(%ss:)?}}-2(%bp), %ax
// ASM-NEXT: movw %ax, %es:8(%di)
// ASM: movw {{(%ss:)?}}-12(%bp), %ax
// ASM-NEXT: movw %ax, %es:10(%di)
// ASM: movw {{(%ss:)?}}(%bp), %ax
// ASM-NEXT: movw %ax, %es:12(%di)
// ASM: movw {{(%ss:)?}}-14(%bp), %ax
// ASM-NEXT: movw %ax, %es:14(%di)
// ASM: movw {{(%ss:)?}}-16(%bp), %ax
// ASM-NEXT: movw %ax, %es:16(%di)
// ASM: movw {{(%ss:)?}}-18(%bp), %ax
// ASM-NEXT: movw %ax, %es:18(%di)
// ASM: leaw 2(%bp), %ax
// ASM-NEXT: movw %ax, %es:20(%di)
// ASM: movw %cs, %ax
// ASM-NEXT: movw %ax, %es:22(%di)
// ASM: movw $com_entry, %ax
// ASM-NEXT: movw %ax, %es:24(%di)
// ASM: movw {{(%ss:)?}}-20(%bp), %ax
// ASM-NEXT: movw %ax, %es:26(%di)
// ASM: cli
// ASM: movw %cs, %dx
// ASM-NEXT: movw %cs, %bx
// ASM-NEXT: movw %dx, %ss
// ASM-NEXT: movw %ax, %sp
// ASM: subw $28, %sp
// ASM: movw %sp, %di
// ASM: movw $__entry_snapshot_scratch, %si
// ASM: movw %bx, %ds
// ASM: movw %dx, %es
// ASM: movw $14, %cx
// ASM: cld
// ASM-NEXT: rep{{.*}}movsw
// ASM: movw %bx, %es
// ASM: movw $0, %ax
// ASM: pushw %ax
// ASM: sti
// ASM-LABEL: preserve_entry:
// ASM-NOT: rep{{.*}}movsw
// ASM: movw %es:{{.*}}, %ax
// ASM: st
// ASM-NOT: retw
// The compact entry changes to its linker stack before the ordinary C frame.
// It has no incoming argument and does not need a synthetic return word.
// ASM-LABEL: no_capture_entry:
// ASM-NOT: pushw
// ASM-NOT: movw {{.*}}, %ss:(
// ASM: cli
// ASM-NOT: pushw
// ASM-NOT: movw {{.*}}, %ss:(
// ASM: movw $__stack_end, %ax
// ASM: movw %dx, %ss
// ASM-NEXT: movw %ax, %sp
// ASM: cld
// ASM-NOT: sti
// ASM-NOT: pushw $0
// ASM: pushw %bp
// ASM: callw {{.*}}use_local
