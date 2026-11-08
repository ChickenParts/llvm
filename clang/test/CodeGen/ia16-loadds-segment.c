// RUN: %clang -target ia16-pc-msdos -march=8086 -mmemory-model=small -S -o - %s | FileCheck %s

typedef struct { unsigned short ip, cs, flags; } frame_t;
typedef frame_t __attribute__((address_space(2))) *frame_ptr_t;
extern unsigned short low_data_segment[];
extern volatile unsigned short value;

[[gnu::interrupt, clang::ia16_loadds(low_data_segment)]]
void irq(frame_ptr_t f) { value = f->flags; }
// CHECK-LABEL: irq:
// CHECK: pushw %ds
// CHECK: movw $"low_data_segment!"@SEG16, %ax
// CHECK: movw %ax, %ds
// CHECK: popw %ds
// CHECK: iretw
