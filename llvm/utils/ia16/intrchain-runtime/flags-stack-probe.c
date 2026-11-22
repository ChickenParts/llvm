// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <ia16intrin.h>
#include <stdint.h>

typedef struct {
	uint16_t ax, bx, cx, dx, si, di, bp, ds, es, flags;
} flags_probe_regs_t;
typedef flags_probe_regs_t __attribute__((address_space(2))) *flags_probe_regs_ss_ptr_t;
typedef volatile uint16_t __attribute__((address_space(3))) *flags_probe_far_u16_ptr_t;

_Static_assert(sizeof(flags_probe_regs_t) == 20,
			   "IA16 interrupt-chain frame must contain ten words");

enum : uint16_t {
	FLAGS_IN = 0x0243u,
	FLAGS_MASK = 0x08D5u,
	COM1 = 0x03F8u,
	COM1_LCR = 0x03FBu,
	COM1_MCR = 0x03FCu,
	COM1_LSR = 0x03FDu,
};

static uint32_t int2f_vector;
static uint16_t psp_segment;

static uint16_t read_ivt_word(uint16_t offset) {
	flags_probe_far_u16_ptr_t address =
		(flags_probe_far_u16_ptr_t)(unsigned long)offset;
	return *address;
}

static void serial_init(void) {
	__builtin_ia16_outb(COM1_LCR, 0x80u);
	__builtin_ia16_outb(COM1, 0x01u);
	__builtin_ia16_outb((uint16_t)(COM1 + 1u), 0x00u);
	__builtin_ia16_outb(COM1_LCR, 0x03u);
	__builtin_ia16_outb((uint16_t)(COM1 + 1u), 0x00u);
	__builtin_ia16_outb(COM1_MCR, 0x03u);
}

static void serial_putc(char value) {
	while ((__builtin_ia16_inb(COM1_LSR) & 0x20u) == 0)
		;
	__builtin_ia16_outb(COM1, (uint8_t)value);
}

static void serial_hex_digit(uint8_t value) {
	value &= 0x0Fu;
	serial_putc((char)(value < 10u ? '0' + value : 'A' + value - 10u));
}

static void serial_hex16(uint16_t value) {
	serial_hex_digit((uint8_t)(value >> 12));
	serial_hex_digit((uint8_t)(value >> 8));
	serial_hex_digit((uint8_t)(value >> 4));
	serial_hex_digit((uint8_t)value);
}

static void serial_text(const char *text) {
	while (*text)
		serial_putc(*text++);
}

/* Keep the builtin in this noinline helper so CodeGen uses its generic
 * copy-in/copy-out state image, like callers that pass a pointer parameter. */
__attribute__((noinline)) static void chain_to_dos(flags_probe_regs_ss_ptr_t regs) {
	__builtin_ia16_intrchain(int2f_vector, regs);
}

/* Each call uses identical code and input registers. The VLA only changes
 * the SS:SP at which the DOS handler runs, making stack-layout sensitivity
 * visible without changing the original consumer probe. */
__attribute__((noinline)) static uint16_t run_probe(uint16_t pad_bytes,
													 uint16_t *stack_sample) {
	volatile uint8_t padding[pad_bytes];
	for (uint16_t index = 0; index != pad_bytes; ++index)
		padding[index] = (uint8_t)index;

	flags_probe_regs_t regs = {
		.ax = 0x1200u,
		.bx = 0xB1B1u,
		.cx = 0xC1C1u,
		.dx = 0xD1D1u,
		.si = 0x5151u,
		.di = 0xD7D7u,
		.bp = 0xB9B9u,
		.ds = psp_segment,
		.es = 0xE5E5u,
		.flags = FLAGS_IN,
	};
	__asm__ volatile("movw %%sp, %0" : "=r"(*stack_sample));
	chain_to_dos((flags_probe_regs_ss_ptr_t)&regs);
	return regs.flags & FLAGS_MASK;
}

static void emit_result(uint16_t pad_bytes) {
	uint16_t stack_sample = 0;
	uint16_t returned_flags = run_probe(pad_bytes, &stack_sample);
	serial_text("PAD ");
	serial_hex16(pad_bytes);
	serial_text(" SP ");
	serial_hex16(stack_sample);
	serial_text(" FLAGS ");
	serial_hex16(returned_flags);
	serial_text("\r\n");
}

[[gnu::section(".text.entry")]]
[[noreturn]] void _start(void) {
	__asm__ volatile("movw %%ds, %0" : "=r"(psp_segment));
	uint16_t offset = read_ivt_word(0x2Fu * 4u);
	uint16_t segment = read_ivt_word((uint16_t)(0x2Fu * 4u + 2u));
	int2f_vector = ((uint32_t)segment << 16) | offset;
	serial_init();
	serial_text("ICFLAGS_BEGIN\r\n");
	emit_result(2u);
	emit_result(4u);
	emit_result(8u);
	emit_result(16u);
	emit_result(32u);
	emit_result(64u);
	emit_result(128u);
	emit_result(256u);
	serial_text("ICFLAGS_DONE\r\n");
	__asm__ volatile("int $0x20");
	for (;;)
		__builtin_ia16_hlt();
}
