#ifndef FIXTURE_CONTEXT_H
#define FIXTURE_CONTEXT_H

typedef struct {
	unsigned short ip, cs, flags;
} ia16_interrupt_frame_t;
typedef ia16_interrupt_frame_t __attribute__((address_space(2))) * ia16_interrupt_frame_ptr_t;

typedef struct {
	unsigned short es, ds, ax, cx, dx, bx, si, di, bp;
} ia16_saved_registers_t;
typedef ia16_saved_registers_t __attribute__((address_space(2))) * ia16_saved_registers_ptr_t;

#define ia16_interrupt_registers() ((ia16_saved_registers_ptr_t) __builtin_ia16_interrupt_registers())

#endif
