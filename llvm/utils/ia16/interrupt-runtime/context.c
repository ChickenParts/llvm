#include "context.h"

extern unsigned short fixture_read_flags(void);

[[gnu::interrupt]] void handler(ia16_interrupt_frame_ptr_t frame) {
	ia16_saved_registers_ptr_t registers = ia16_interrupt_registers();
	volatile unsigned short    locals[4];
	locals[0] = frame->ip;
	locals[1] = frame->cs;
	locals[2] = frame->flags;
	locals[3] = fixture_read_flags();
	if (locals[1] != 0x1000 || !(locals[2] & 0x0400) || (locals[3] & 0x0400) || registers->ax != 0x1122 ||
		registers->bx != 0x3344 || registers->cx != 0x5566 || registers->dx != 0x7788 || registers->si != 0x99aa ||
		registers->di != 0xbbcc || registers->bp != 0xddee || registers->ds != 0x3000 || registers->es != 0x4000) {
		__builtin_ia16_outb(0xf4, 0x20);
		for (;;) {
		}
	}
	registers->ax = 0xa123;
	registers->bx = 0xb234;
	registers->ds = 0x5000;
	registers->es = 0x6000;
	frame->flags  = locals[2] ^ 1;
}
