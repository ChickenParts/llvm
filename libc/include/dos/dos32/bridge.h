// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#ifndef LLVM_LIBC_DOS32_BRIDGE_H
#define LLVM_LIBC_DOS32_BRIDGE_H
#include <stddef.h>
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif

/* DPMI 0.9 function 0300 register image. Initialize reserved, ss, and sp to
   zero to request the host's real-mode stack. The real-mode carry flag is
   reported in flags; it is independent of failure of the DPMI call itself. */
typedef struct __attribute__((packed)) dos32_rm_regs {
  uint32_t edi, esi, ebp, reserved, ebx, edx, ecx, eax;
  uint16_t flags, es, ds, fs, gs, ip, cs, sp, ss;
} dos32_rm_regs;

typedef struct dos32_dos_memory {
  uint16_t segment, selector;
} dos32_dos_memory;

int dos32_rm_interrupt(unsigned interrupt_number, dos32_rm_regs *registers);
int dos32_dos_alloc(size_t bytes, dos32_dos_memory *block);
int dos32_dos_free(dos32_dos_memory *block);
int dos32_conventional_read(void *destination, uint32_t address, size_t size);
int dos32_conventional_write(uint32_t address, const void *source, size_t size);
/* One managed, non-reentrant INT 33h callback. See BRIDGE.md for locking,
   callback restrictions, and the mandatory ownership-safe removal protocol. */
typedef void (*dos32_mouse_callback_fn)(dos32_rm_regs *, void *);
int dos32_mouse_callback_install(dos32_mouse_callback_fn handler, void *context,
                                 void *extra_data, size_t extra_size,
                                 unsigned event_mask);
int dos32_mouse_callback_address(uint16_t *segment, uint16_t *offset);
int dos32_mouse_callback_remove(void);
/* Disable virtual interrupts and return their prior state (0 or 1). */
int dos32_interrupt_disable(void);
/* Restore a state returned by dos32_interrupt_disable. */
int dos32_interrupt_restore(int previous);
uint8_t dos32_in8(uint16_t port);
void dos32_out8(uint16_t port, uint8_t value);
#ifdef __cplusplus
}
#endif
#endif
