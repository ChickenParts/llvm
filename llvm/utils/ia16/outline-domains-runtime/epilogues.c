// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
extern void sink(unsigned, unsigned, unsigned, unsigned);
struct input {
  unsigned a, b, c, d;
  unsigned *p;
};

#define UNIT(N) __attribute__((section(".text.probe.domain.u" #N)))
#define FAR [[clang::ia16_far]]
#define STD __attribute__((stdcall))
#define NOINLINE __attribute__((noinline))

#define BODY(N, EXTRA)                                                         \
  unsigned s = 0, x = t->a ^ N, y = t->b + N;                                  \
  for (unsigned i = 0; i < n; ++i) {                                           \
    s += t->p[i] * x;                                                         \
    x = x * 3 + y;                                                            \
    if (t->p[i] == N)                                                         \
      sink(s, x, y, i);                                                       \
  }                                                                           \
  sink(x, y, m, s);                                                           \
  return ((unsigned long)s << 16) | (x + m + N + EXTRA);

#define FN(ATTR, NAME, N)                                                      \
  ATTR NOINLINE unsigned long NAME##N(struct input *t, unsigned n,             \
                                      unsigned m) { BODY(N, 0) }

#define FN8(ATTR, NAME, N)                                                     \
  ATTR NOINLINE unsigned long NAME##N(struct input *t, unsigned n,             \
                                      unsigned m, unsigned extra) {           \
    BODY(N, extra)                                                            \
  }

#define GROUP(N)                                                              \
  FN(UNIT(N), near_, N)                                                        \
  FN(FAR UNIT(N), far_, N)                                                     \
  FN(STD UNIT(N), std_, N)                                                     \
  FN(FAR STD UNIT(N), farstd_, N)                                              \
  FN(, implicit_, N)
GROUP(1)
GROUP(2)
GROUP(3)
GROUP(4)
GROUP(5)
GROUP(6)
GROUP(7)

// Different immediate stack pop counts must have different helpers.
#define EXTRA_GROUP(N)                                                        \
  FN8(STD UNIT(N), std8_, N)                                                   \
  FN8(FAR STD UNIT(N), farstd8_, N)
EXTRA_GROUP(1)
EXTRA_GROUP(2)
EXTRA_GROUP(3)

// DOS places implicit far functions into .fartext.<function>, independently
// of the ordinary .text family.
FN(FAR, farimplicit_, 1)
FN(FAR, farimplicit_, 2)
FN(FAR, farimplicit_, 3)
