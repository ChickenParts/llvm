/* Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
 * SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
 */

typedef unsigned short word_t;
typedef struct { word_t ax, bx, cx, dx, si, di, bp, ds, es, flags; } regs_t;
extern void observe(word_t value);
extern void mutate(regs_t* registers);
void probe(void) {
	for (word_t field = 0; field < 4; ++field) {
		regs_t input = {.ax=0xD7C0u,.bx=0x4348u,.cx=0x444Fu,.dx=0x5349u,
			.si=0x1234u,.di=0x5678u,.bp=0x2345u,.ds=0x3456u,.es=0x4567u};
		if (field == 0) input.ax ^= 1u;
		if (field == 1) input.bx ^= 1u;
		if (field == 2) input.cx ^= 1u;
		if (field == 3) input.dx ^= 1u;
		observe(input.cx);
		regs_t output = input;
		mutate(&output);
		observe(output.ax == input.ax && output.bx == input.bx && output.cx == input.cx && output.dx == input.dx &&
			output.si == input.si && output.di == input.di && output.bp == input.bp && output.ds == input.ds && output.es == input.es);
	}
}
