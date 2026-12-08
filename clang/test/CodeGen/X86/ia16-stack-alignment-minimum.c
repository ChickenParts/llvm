// RUN: not %clang_cc1 -triple ia16-pc-msdos -target-cpu i386 -std=gnu23 \
// RUN:   -ffreestanding -O2 -Wno-excessive-regsave -mstack-alignment=1 \
// RUN:   -S -o /dev/null %s 2>&1 | FileCheck %s --check-prefix=ERR
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu i386 -std=gnu23 \
// RUN:   -ffreestanding -O2 -Wno-excessive-regsave -mstack-alignment=2 \
// RUN:   -S -o /dev/null %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -target-cpu i386 -std=gnu23 \
// RUN:   -ffreestanding -O2 -Wno-excessive-regsave -mstack-alignment=4 \
// RUN:   -S -o /dev/null %s

typedef struct {
  unsigned short ip, cs, flags;
} interrupt_frame_t;
typedef interrupt_frame_t __attribute__((address_space(2))) *frame_ptr_t;

[[gnu::interrupt]] void handler(frame_ptr_t frame) {
  (void)frame;
  volatile char *p = __builtin_alloca(__builtin_ia16_read_sp() - 5);
  p[0] = 0;
}

// ERR: error: IA-16 stack alignment must be at least 2 bytes (requested 1)
