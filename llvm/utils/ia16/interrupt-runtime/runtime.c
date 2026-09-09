typedef struct {
	unsigned short ip, cs, flags;
} ia16_interrupt_frame_t;
typedef ia16_interrupt_frame_t __attribute__((address_space(2))) * ia16_interrupt_frame_ptr_t;

extern unsigned short fixture_read_flags(void);

[[gnu::interrupt]] void handler(ia16_interrupt_frame_ptr_t frame) {
	volatile unsigned short locals[4];
	locals[0] = frame->ip;
	locals[1] = frame->cs;
	locals[2] = frame->flags;
	locals[3] = fixture_read_flags();
	if (locals[1] != 0x1000 || !(locals[2] & 0x0400) || (locals[3] & 0x0400)) {
		__builtin_ia16_outb(0xf4, 0x20);
		for (;;) {
		}
	}
	/* Toggle CF in the actual CPU frame; IRET must restore every other bit. */
	frame->flags = locals[2] ^ 1;
}
