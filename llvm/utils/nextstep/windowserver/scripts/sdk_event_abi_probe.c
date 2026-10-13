/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */

#include <stddef.h>
#include <bsd/dev/m68k/evio.h>

#define ABI_ASSERT(name, expression) \
  typedef char abi_assert_##name[(expression) ? 1 : -1]

ABI_ASSERT(port_t_is_32_bits, sizeof(port_t) == 4);
ABI_ASSERT(ev_offsets_is_8_bytes, sizeof(EvOffsets) == 8);
ABI_ASSERT(ev_globals_offset_is_zero,
           offsetof(EvOffsets, evGlobalsOffset) == 0);
ABI_ASSERT(ev_shmem_offset_is_four,
           offsetof(EvOffsets, evShmemOffset) == 4);
ABI_ASSERT(ev_globals_lleq_is_74,
           offsetof(EvGlobals, lleq) == 74);
ABI_ASSERT(evio_set_screen_is_24_bytes,
           sizeof(struct evioSetScreen) == 24);
ABI_ASSERT(evio_set_screen_total_shmem_size_is_zero,
           offsetof(struct evioSetScreen, totalShmemSize) == 0);
ABI_ASSERT(evio_set_screen_total_screens_is_four,
           offsetof(struct evioSetScreen, totalScreens) == 4);
ABI_ASSERT(evio_set_screen_screen_index_is_eight,
           offsetof(struct evioSetScreen, screenIndex) == 8);
ABI_ASSERT(evio_set_screen_screen_shmem_size_is_twelve,
           offsetof(struct evioSetScreen, screenShmemSize) == 12);
ABI_ASSERT(evio_set_screen_screen_bounds_is_sixteen,
           offsetof(struct evioSetScreen, screenBounds) == 16);
ABI_ASSERT(eviosep_is_nextstep31_value,
           (unsigned long)EVIOSEP == 0x80046501UL);
ABI_ASSERT(eviost_is_nextstep31_value,
           (unsigned long)EVIOST == 0x20006546UL);
ABI_ASSERT(eviiosscr_is_nextstep31_value,
           (unsigned long)EVIOSSCR == 0xc0186504UL);

int nextstep_sdk_event_abi_probe(void)
{
  return (int)(sizeof(EvOffsets) + offsetof(EvGlobals, lleq));
}
