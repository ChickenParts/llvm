// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -S -o - %s | FileCheck %s

typedef struct { unsigned short ip, cs, flags; } frame_t;
typedef frame_t __attribute__((address_space(2))) *frame_ptr_t;
extern unsigned short bottom[], top[], scratch[6], low_data_segment[];
[[gnu::interrupt, clang::ia16_loadds(low_data_segment),
  clang::ia16_private_stack(bottom, top, scratch, low_data_segment)]]
void irq(frame_ptr_t f) { f->flags |= 1; }
// CHECK-LABEL: irq:
// CHECK: $"low_data_segment!"@SEG16
// CHECK: %ss
// CHECK: iretw
