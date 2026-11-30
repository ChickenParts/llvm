// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <dos32/bridge.h>
#include <errno.h>
#include <stdint.h>
#include <stdlib.h>

/* Diagnostic symbol: the public callback itself uses only the public frame. */
extern unsigned char __dos32_callback_stack[];
/* Runtime-only white-box probe: reserve real host slots without registering
 * them. */
extern int __dos32_callback_allocate(dos32_rm_regs *, uint16_t *, uint16_t *);
extern int __dos32_callback_free(unsigned, unsigned);
static dos32_rm_regs reserved_frames[256];
static uint16_t reserved_segment[256], reserved_offset[256];
typedef struct {
  uint16_t events, buttons, x, y;
} sample;
static volatile sample ring[8], latest;
static volatile unsigned head, tail, count, overflow;
static volatile uintptr_t stack_address;

[[gnu::noinline]] static void event(dos32_rm_regs *r, void *context) {
  volatile unsigned char local = 0;
  if (context)
    ++*(volatile unsigned *)context;
  sample s = {(uint16_t)r->eax, (uint16_t)r->ebx, (uint16_t)r->ecx,
              (uint16_t)r->edx};
  stack_address = (uintptr_t)&local;
  latest = s;
  unsigned next = (tail + 1) & 7;
  if (next == head)
    overflow = 1;
  else {
    ring[tail] = s;
    tail = next;
  }
  ++count;
}

static void serial_init(void) {
  dos32_out8(0x3f9, 0);
  dos32_out8(0x3fb, 0x80);
  dos32_out8(0x3f8, 1);
  dos32_out8(0x3f9, 0);
  dos32_out8(0x3fb, 3);
  dos32_out8(0x3fa, 0xc7);
  dos32_out8(0x3fc, 0x0b);
}
static void message(const char *s) {
  while (*s) {
    while (!(dos32_in8(0x3fd) & 0x20)) {
    }
    dos32_out8(0x3f8, *s++);
  }
}
static int bad(const char *s) {
  message(s);
  return 1;
}
static int exchange(unsigned mask, uint16_t seg, uint16_t off,
                    dos32_rm_regs *r) {
  *r = (dos32_rm_regs){0};
  r->eax = 0x14;
  r->ecx = mask;
  r->es = seg;
  r->edx = off;
  return dos32_rm_interrupt(0x33, r);
}
int main(void) {
  serial_init();
  if (dos32_mouse_callback_install(event, 0, (void *)(uintptr_t)0xfffffff0u, 64,
                                   0x7f) != -1 ||
      errno != EINVAL || dos32_mouse_callback_remove())
    return bad("CALLBACK_FAIL:invalid retry\r\n");
  unsigned reservations = 0;
  while (reservations < 256 &&
         !__dos32_callback_allocate(&reserved_frames[reservations],
                                    &reserved_segment[reservations],
                                    &reserved_offset[reservations]))
    ++reservations;
  if (!reservations || reservations == 256)
    return bad("CALLBACK_FAIL:host quota not reached\r\n");
  int quota_previous = dos32_interrupt_disable();
  if (dos32_mouse_callback_install(event, 0, 0, 0, 0x7f) != -1 ||
      errno != EIO || dos32_mouse_callback_remove() ||
      dos32_interrupt_disable() != 0 || dos32_interrupt_restore(quota_previous))
    return bad("CALLBACK_FAIL:allocation rollback\r\n");
  while (reservations) {
    --reservations;
    if (__dos32_callback_free(reserved_segment[reservations],
                              reserved_offset[reservations]))
      return bad("CALLBACK_FAIL:reservation cleanup\r\n");
  }
  message("CALLBACK_QUOTA_RETRY\r\n");
  /* Ask the host to lock a range outside this program. Some conforming hosts
     ignore locking requests, so accept success only after clean removal. */
  int lock_probe = dos32_mouse_callback_install(
      event, 0, (void *)(uintptr_t)0x70000000u, 4096, 0x7f);
  if (lock_probe < 0) {
    if (errno != ENOMEM || dos32_mouse_callback_remove())
      return bad("CALLBACK_FAIL:lock rollback\r\n");
    message("CALLBACK_LOCK_REJECTED\r\n");
  } else {
    if (dos32_mouse_callback_remove())
      return bad("CALLBACK_FAIL:lock cleanup\r\n");
    message("CALLBACK_LOCK_ACCEPTED\r\n");
  }
  unsigned *heap_count = malloc(sizeof(*heap_count));
  if (!heap_count)
    return bad("CALLBACK_FAIL:heap\r\n");
  *heap_count = 0;
  int prior = dos32_interrupt_disable();
  if (prior < 0 || dos32_interrupt_disable() != 0 ||
      dos32_mouse_callback_install(event, heap_count, heap_count,
                                   sizeof(*heap_count), 0x7f) ||
      dos32_interrupt_disable() != 0 || dos32_interrupt_restore(prior))
    return bad("CALLBACK_FAIL:install or virtual state\r\n");
  uint16_t segment, offset;
  if (dos32_mouse_callback_address(&segment, &offset))
    return bad("CALLBACK_FAIL:address\r\n");
  message("CALLBACK_READY\r\n");
  while (count < 1) {
  }
  message("CALLBACK_MOVED\r\n");
  while (count < 2) {
  }
  message("CALLBACK_PRESSED\r\n");
  while (count < 3) {
  }
  message("CALLBACK_DRAGGED\r\n");
  while (count < 4) {
  }
  message("CALLBACK_RELEASED\r\n");
  for (unsigned n = 0; n < 10; ++n) {
    while (count < n + 5) {
    }
    message("CALLBACK_TICK");
    char digit[2] = {(char)('0' + n), 0};
    message(digit);
    message("\r\n");
  }
  prior = dos32_interrupt_disable();
  if (tail != 7 || !overflow || !(ring[0].events & 1) ||
      !(ring[1].events & 2) || !(ring[1].buttons & 1) ||
      !(ring[2].events & 1) || !(ring[2].buttons & 1) ||
      !(ring[3].events & 4) || (ring[3].buttons & 1) ||
      stack_address < (uintptr_t)__dos32_callback_stack + 16 + 4096 ||
      stack_address >= (uintptr_t)__dos32_callback_stack + 16 + 8192)
    return bad("CALLBACK_FAIL:event order or stack\r\n");
  if (*heap_count != count)
    return bad("CALLBACK_FAIL:heap context\r\n");
  sample last = latest;
  head = tail;
  overflow = 0;
  dos32_rm_regs query = {.eax = 3};
  if (dos32_rm_interrupt(0x33, &query) || (uint16_t)query.ecx != last.x ||
      (uint16_t)query.edx != last.y ||
      ((uint16_t)query.ebx & 7) != last.buttons)
    return bad("CALLBACK_FAIL:overflow resync\r\n");
  dos32_rm_regs displaced;
  if (exchange(0, 0, 0, &displaced) || displaced.es != segment ||
      (uint16_t)displaced.edx != offset ||
      dos32_mouse_callback_remove() != -1 || errno != EBUSY ||
      dos32_interrupt_disable() != 0)
    return bad("CALLBACK_FAIL:ownership refusal\r\n");
  uint16_t still_segment, still_offset;
  if (dos32_mouse_callback_address(&still_segment, &still_offset) ||
      still_segment != segment || still_offset != offset ||
      exchange(0x7f, segment, offset, &displaced) || displaced.es != 0 ||
      (uint16_t)displaced.edx != 0 || dos32_interrupt_restore(prior))
    return bad("CALLBACK_FAIL:ownership retry\r\n");
  unsigned before_retry = count;
  message("CALLBACK_RESTORED\r\n");
  while (count < before_retry + 1) {
  }
  message("CALLBACK_REPRESSED\r\n");
  while (count < before_retry + 2) {
  }
  prior = dos32_interrupt_disable();
  if (!(ring[7].events & 2) || !(ring[7].buttons & 1) ||
      !(ring[0].events & 4) || (ring[0].buttons & 1) || *heap_count != count ||
      dos32_mouse_callback_remove() || dos32_interrupt_disable() != 0 ||
      dos32_interrupt_restore(prior))
    return bad("CALLBACK_FAIL:restored callback or removal\r\n");
  if (dos32_mouse_callback_address(&segment, &offset) != -1)
    return bad("CALLBACK_FAIL:callback still allocated\r\n");
  unsigned final_count = count;
  query = (dos32_rm_regs){.eax = 3};
  if (dos32_rm_interrupt(0x33, &query))
    return bad("CALLBACK_FAIL:post-remove query\r\n");
  uint16_t before_x = query.ecx;
  message("CALLBACK_REMOVED\r\n");
  do {
    query = (dos32_rm_regs){.eax = 3};
    if (dos32_rm_interrupt(0x33, &query))
      return bad("CALLBACK_FAIL:post-remove motion\r\n");
  } while ((uint16_t)query.ecx == before_x);
  if (count != final_count)
    return bad("CALLBACK_FAIL:callback after removal\r\n");
  free(heap_count);
  message("CALLBACK_PASS\r\n");
  return 0;
}
