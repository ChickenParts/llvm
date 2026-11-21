// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mrelocation-model static -mmemory-model=small -std=gnu23 -O0 -ffreestanding -fno-builtin -Wall -Wextra -Werror -S -o - %s | FileCheck %s --check-prefix=O0
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mrelocation-model static -mmemory-model=small -std=gnu23 -O1 -ffreestanding -fno-builtin -Wall -Wextra -Werror -S -o - %s | FileCheck %s --check-prefix=O1
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu 8086 -mrelocation-model static -mmemory-model=small -std=gnu23 -Oz -ffreestanding -fno-builtin -Wall -Wextra -Werror -S -o - %s | FileCheck %s --check-prefix=OZ

typedef unsigned char __attribute__((address_space(2))) *stack_byte_ptr_t;
typedef unsigned char __far *far_byte_ptr_t;

extern void consume(far_byte_ptr_t buffer);
extern void *memset(void *buffer, int value, unsigned short size);

void aggregate_on_stack(void) {
  unsigned char buffer[136] = {0};
  consume((far_byte_ptr_t)(stack_byte_ptr_t)&buffer[0]);
}

void ordinary_near_memset(unsigned char *buffer) {
  (void)memset(buffer, 0, 136);
}

// The aggregate is in AS2/SS and must be initialized through SS at every
// optimization level. It must not call the AS0/DS near memset ABI.
// O0-LABEL: aggregate_on_stack:
// O0-NOT: callw memset
// O0: movb $0, %ss:
// O0-NOT: callw memset
// O1-LABEL: aggregate_on_stack:
// O1-NOT: callw memset
// O1: movb $0, %ss:
// O1-NOT: callw memset
// OZ-LABEL: aggregate_on_stack:
// OZ-NOT: callw memset
// OZ: movw %es, %[[SAVED_ES:[a-z]+]]
// OZ: pushw %ss
// OZ-NEXT: popw %es
// OZ: cld
// OZ: movb $0, %al
// OZ: movw $136, %cx
// OZ: rep;stosb %al, %es:(%di)
// OZ: movw %[[SAVED_ES]], %es
// OZ-NOT: callw memset

// A genuine near pointer keeps the ordinary DS-based memset call ABI.
// O0-LABEL: ordinary_near_memset:
// O0: callw memset
// O1-LABEL: ordinary_near_memset:
// O1: callw memset
// OZ-LABEL: ordinary_near_memset:
// OZ: callw memset
