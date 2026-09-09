#include <ia16intrin.h>
#ifndef NEGATIVE
#define NEGATIVE 0
#endif
#ifndef TEST_SP
#define TEST_SP 0xe000
#endif
#define CONTEXT                                                                \
  ((ia16_context_t){.ax = (0x1111 ^ NEGATIVE),                                 \
                    .bx = 0x2222,                                              \
                    .cx = 0x3333,                                              \
                    .dx = 0x4444,                                              \
                    .si = 0x5555,                                              \
                    .di = 0x6666,                                              \
                    .bp = 0x7777,                                              \
                    .ds = 0x4567,                                              \
                    .es = 0x5678,                                              \
                    .ss = 0x3000,                                              \
                    .sp = TEST_SP,                                              \
                    .cs = 0x2000,                                              \
                    .ip = 0x0100,                                              \
                    .flags = TEST_FLAGS})
volatile ia16_context_t source = CONTEXT;
volatile unsigned evaluations = 0;
void entry(void) {
#if TEST_MODE == 0
  ia16_context_transfer(CONTEXT);
#elif TEST_MODE == 1
  ia16_context_transfer((++evaluations, source));
#else
  ia16_context_t local = source;
  ia16_context_ss_ptr_t p = (ia16_context_ss_ptr_t)&local;
  ia16_context_transfer((++evaluations, *p));
#endif
}
