// RUN: split-file %s %t
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=small -std=c23 -x c-header -emit-pch -o %t/attrs.pch %t/attrs.h
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mmemory-model=small -std=c23 -include-pch %t/attrs.pch -emit-llvm -o - %t/use.c | FileCheck %s
// CHECK: "ia16-loadds-segment"="segment"
// CHECK-SAME: "ia16-private-stack-segment"="segment"
//--- attrs.h
typedef struct { unsigned short ip, cs, flags; } frame_t;
typedef frame_t __attribute__((address_space(2))) *frame_ptr_t;
extern unsigned short bottom[], top[], scratch[6], segment[];
[[gnu::interrupt, clang::ia16_loadds(segment),
  clang::ia16_private_stack(bottom, top, scratch, segment)]]
void irq(frame_ptr_t);
//--- use.c
void irq(frame_ptr_t frame) { frame->flags &= ~1u; }
