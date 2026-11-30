// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include "hdr/errno_macros.h"
#include "src/__support/libc_errno.h"
#include <dos32/bridge.h>
#include <stdint.h>

extern "C" {
extern unsigned char __dos32_text_start[], __dos32_text_end[], _end[];
uint32_t __llvm_libc_dos_get_cs(void), __llvm_libc_dos_get_ds(void);
int __llvm_libc_dos_dpmi_get_segment_base(uint32_t, uint32_t *);
int __llvm_libc_dos_dpmi_lock_linear_region(uint32_t, uint32_t);
int __llvm_libc_dos_dpmi_unlock_linear_region(uint32_t, uint32_t);
int __dos32_callback_allocate(dos32_rm_regs *, uint16_t *, uint16_t *);
int __dos32_callback_free(unsigned, unsigned);
int __dos32_vif_disable(void);
void __dos32_vif_restore(int);

uint16_t __dos32_callback_ds, __dos32_callback_old_ss;
uint32_t __dos32_callback_old_esp;
void *__dos32_callback_context;
dos32_mouse_callback_fn __dos32_callback_handler;
dos32_rm_regs __dos32_callback_frame;
__attribute__((aligned(16))) unsigned char __dos32_callback_stack[8192 + 32];
uint32_t __dos32_callback_stack_fault;
}

namespace {
enum Phase { Idle, Detached, Attached, Unknown };
struct CallbackState {
  Phase phase;
  bool allocated, image_locked, extra_locked;
  uint16_t segment, offset, old_segment, old_offset, old_mask;
  uint32_t image_address, image_size, extra_address, extra_size;
};
CallbackState state{};

int fail(int error) {
  LIBC_NAMESPACE::libc_errno = error;
  return -1;
}
bool add(uint32_t a, uint32_t b, uint32_t &out) {
  if (b > UINT32_MAX - a)
    return false;
  out = a + b;
  return true;
}
bool contains(uint32_t start, uint32_t size, uint32_t value) {
  return value >= start && value - start < size;
}
// Called only after a successful ownership check or before registration.
// Keep failed locks or callback allocation recorded for a later retry.
bool cleanup() {
  state.phase = Detached;
  if (state.allocated) {
    if (__dos32_callback_free(state.segment, state.offset))
      return false;
    state.allocated = false;
  }
  if (state.extra_locked) {
    if (__llvm_libc_dos_dpmi_unlock_linear_region(state.extra_address,
                                                  state.extra_size))
      return false;
    state.extra_locked = false;
  }
  if (state.image_locked) {
    if (__llvm_libc_dos_dpmi_unlock_linear_region(state.image_address,
                                                  state.image_size))
      return false;
    state.image_locked = false;
  }
  state = {};
  __dos32_callback_handler = nullptr;
  __dos32_callback_context = nullptr;
  return true;
}
bool exchange(unsigned mask, uint16_t segment, uint16_t offset,
              dos32_rm_regs &regs) {
  regs = {};
  regs.eax = 0x14;
  regs.ecx = mask;
  regs.es = segment;
  regs.edx = offset;
  return dos32_rm_interrupt(0x33, &regs) == 0;
}
} // namespace

extern "C" int dos32_interrupt_disable(void) { return __dos32_vif_disable(); }
extern "C" int dos32_interrupt_restore(int previous) {
  if (previous != 0 && previous != 1)
    return fail(EINVAL);
  __dos32_vif_restore(previous);
  return 0;
}

extern "C" int dos32_mouse_callback_install(dos32_mouse_callback_fn handler,
                                            void *context, void *extra_data,
                                            size_t extra_size,
                                            unsigned event_mask) {
  if (!handler || !event_mask || (event_mask & ~0x7fu) ||
      (!!extra_data != !!extra_size))
    return fail(EINVAL);
  const int previous = __dos32_vif_disable();
  if (state.phase != Idle) {
    __dos32_vif_restore(previous);
    return fail(EBUSY);
  }
  state.phase = Detached;
  uint32_t cs_base = 0, ds_base = 0, image_end = 0, extra_end = 0;
  const uint32_t cs = __llvm_libc_dos_get_cs();
  const uint32_t ds = __llvm_libc_dos_get_ds();
  const uint32_t image_size = reinterpret_cast<uintptr_t>(_end);
  const uint32_t code = reinterpret_cast<uintptr_t>(handler);
  const uint32_t context_offset = reinterpret_cast<uintptr_t>(context);
  const uint32_t extra_offset = reinterpret_cast<uintptr_t>(extra_data);
  const uint32_t text_start = reinterpret_cast<uintptr_t>(__dos32_text_start);
  const uint32_t text_end = reinterpret_cast<uintptr_t>(__dos32_text_end);
  bool valid =
      cs && ds && image_size && text_start < text_end && code >= text_start &&
      code < text_end &&
      __llvm_libc_dos_dpmi_get_segment_base(cs, &cs_base) == 0 &&
      __llvm_libc_dos_dpmi_get_segment_base(ds, &ds_base) == 0 &&
      cs_base == ds_base && add(ds_base, image_size, image_end) &&
      (!extra_size || (add(extra_offset, extra_size, extra_end) &&
                       add(ds_base, extra_offset, state.extra_address) &&
                       add(ds_base, extra_end, extra_end))) &&
      (!context || contains(0, image_size, context_offset) ||
       (extra_size && contains(extra_offset, extra_size, context_offset)));
  if (!valid) {
    state = {};
    __dos32_vif_restore(previous);
    return fail(EINVAL);
  }
  state.image_address = ds_base;
  state.image_size = image_size;
  state.extra_size = extra_size;
  __dos32_callback_ds = ds;
  __dos32_callback_handler = handler;
  __dos32_callback_context = context;
  __dos32_callback_frame = {};
  __dos32_callback_stack_fault = 0;
  for (unsigned i = 0; i != 16; ++i) {
    __dos32_callback_stack[i] = 0xa5;
    __dos32_callback_stack[8192 + 16 + i] = 0x5a;
  }
  if (__llvm_libc_dos_dpmi_lock_linear_region(state.image_address,
                                              state.image_size)) {
    state = {};
    __dos32_vif_restore(previous);
    return fail(ENOMEM);
  }
  state.image_locked = true;
  if (extra_size && __llvm_libc_dos_dpmi_lock_linear_region(state.extra_address,
                                                            extra_size)) {
    (void)cleanup();
    __dos32_vif_restore(previous);
    return fail(ENOMEM);
  }
  state.extra_locked = extra_size != 0;
  if (__dos32_callback_allocate(&__dos32_callback_frame, &state.segment,
                                &state.offset)) {
    (void)cleanup();
    __dos32_vif_restore(previous);
    return fail(EIO);
  }
  state.allocated = true;
  dos32_rm_regs regs;
  if (!exchange(event_mask, state.segment, state.offset, regs) ||
      (regs.es == state.segment && (uint16_t)regs.edx == state.offset)) {
    state.phase = Unknown;
    __dos32_vif_restore(previous);
    return fail(EIO);
  }
  state.old_segment = regs.es;
  state.old_offset = regs.edx;
  state.old_mask = regs.ecx;
  state.phase = Attached;
  __dos32_vif_restore(previous);
  return 0;
}

extern "C" int dos32_mouse_callback_address(uint16_t *segment,
                                            uint16_t *offset) {
  if (!segment || !offset)
    return fail(EINVAL);
  const int previous = __dos32_vif_disable();
  if (!state.allocated) {
    __dos32_vif_restore(previous);
    return fail(EINVAL);
  }
  *segment = state.segment;
  *offset = state.offset;
  __dos32_vif_restore(previous);
  return 0;
}

extern "C" int dos32_mouse_callback_remove(void) {
  const int previous = __dos32_vif_disable();
  if (state.phase == Idle) {
    __dos32_vif_restore(previous);
    return 0;
  }
  if (state.phase == Unknown) {
    __dos32_vif_restore(previous);
    return fail(EBUSY);
  }
  if (state.phase == Attached) {
    dos32_rm_regs prior;
    if (!exchange(state.old_mask, state.old_segment, state.old_offset, prior)) {
      __dos32_vif_restore(previous);
      return fail(EIO);
    }
    if (prior.es != state.segment || (uint16_t)prior.edx != state.offset) {
      dos32_rm_regs restored;
      if (!exchange((uint16_t)prior.ecx, prior.es, (uint16_t)prior.edx,
                    restored) ||
          restored.es != state.old_segment ||
          (uint16_t)restored.edx != state.old_offset ||
          (uint16_t)restored.ecx != state.old_mask)
        state.phase = Unknown;
      __dos32_vif_restore(previous);
      return fail(EBUSY);
    }
    state.phase = Detached;
  }
  const bool corrupt = __dos32_callback_stack_fault != 0;
  const bool done = cleanup();
  __dos32_vif_restore(previous);
  if (!done)
    return fail(EIO);
  return corrupt ? fail(EOVERFLOW) : 0;
}
