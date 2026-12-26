typedef unsigned long word_t;

word_t yolk_test_impl(void *self, void *selector, word_t a, word_t b,
                      word_t c, word_t d, word_t e, word_t f, word_t g,
                      word_t h, word_t i, word_t j);

__attribute__((objc_root_class))
@interface RuntimeRoot {
  void *isa;
}
+ (word_t)sum:(word_t)a b:(word_t)b c:(word_t)c d:(word_t)d e:(word_t)e
             f:(word_t)f g:(word_t)g h:(word_t)h i:(word_t)i j:(word_t)j;
@end

@implementation RuntimeRoot
+ (word_t)sum:(word_t)a b:(word_t)b c:(word_t)c d:(word_t)d e:(word_t)e
             f:(word_t)f g:(word_t)g h:(word_t)h i:(word_t)i j:(word_t)j {
  return yolk_test_impl(self, _cmd, a, b, c, d, e, f, g, h, i, j);
}
@end

int test_entry(void) {
  return [RuntimeRoot sum:1 b:2 c:3 d:4 e:5 f:6 g:7 h:8 i:9 j:10] ==
                 YOLK_RUNTIME_EXPECTED
             ? 0
             : 1;
}
