typedef struct {
	unsigned short ax, bx, cx, dx, si, di, bp, ds, es, flags;
} ia16_register_frame_t;
typedef ia16_register_frame_t __attribute__((address_space(2))) * ia16_register_frame_ss_ptr_t;
extern void           chain_target(void);
extern unsigned short chain_read_state(void);
extern unsigned short chain_seed(void);

#ifdef OPAQUE_SS_POINTER
[[gnu::noinline]] void chain_invoke(ia16_register_frame_ss_ptr_t frame) {
	__builtin_ia16_intrchain(0x10000000UL | (unsigned short) chain_target, frame);
}
#endif

unsigned short chain_test(void) {
	ia16_register_frame_t   frame;
	volatile unsigned short guard[2];
	unsigned short          caller_flags = chain_read_state();
	unsigned short          live_seed    = chain_seed();
	guard[0]                             = 0x5aa5;
	guard[1]                             = 0xa55a;
	frame.ax                             = 0x1122;
	frame.bx                             = 0x3344;
	frame.cx                             = 0x5566;
	frame.dx                             = 0x7788;
	frame.si                             = 0x99aa;
	frame.di                             = 0xbbcc;
	frame.bp                             = 0xddee;
	frame.ds                             = 0x1111;
	frame.es                             = 0x2222;
	frame.flags                          = 0x0747; /* Input TF/IF/DF/CF: live target must clear TF/IF. */
#ifdef OPAQUE_SS_POINTER
	chain_invoke((ia16_register_frame_ss_ptr_t) &frame);
#elif defined(PLAIN_LOCAL_POINTER)
	__builtin_ia16_intrchain(0x10000000UL | (unsigned short) chain_target, &frame);
#else
	__builtin_ia16_intrchain(0x10000000UL | (unsigned short) chain_target, (ia16_register_frame_ss_ptr_t) &frame);
#endif
	unsigned short returned_flags = chain_read_state();
	if ((returned_flags & 0x0400) || ((returned_flags ^ caller_flags) & 0x0200) || live_seed != 0x1357 ||
		guard[0] != 0x5aa5 || guard[1] != 0xa55a)
		return 0x26;
	if (frame.ax != 0xa123 || frame.bx != 0x3344 || frame.cx != 0x5566 || frame.dx != 0x7788 || frame.si != 0x99aa ||
		frame.di != 0xbbcc || frame.bp != 0xddee || frame.ds != 0x5000 || frame.es != 0x6000 ||
		(frame.flags & 0x0fd5) != 0x0444)
		return 0x27;
	return 0x10;
}
