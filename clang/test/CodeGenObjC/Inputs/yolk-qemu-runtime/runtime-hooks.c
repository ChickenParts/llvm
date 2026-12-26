typedef unsigned long word_t;

word_t yolk_test_impl(void *self, void *selector, word_t a, word_t b,
                      word_t c, word_t d, word_t e, word_t f, word_t g,
                      word_t h, word_t i, word_t j) {
  (void)self;
  (void)selector;
  return a + b + c + d + e + f + g + h + i + j;
}

void *yolk_objc_get_class_v1(const char *name) {
  static word_t class_object;
  (void)name;
  return &class_object;
}

void *yolk_objc_resolve_v1(void *receiver, void *selector,
                           const char *type_encoding, unsigned long long hash) {
  (void)receiver;
  (void)selector;
  (void)type_encoding;
  (void)hash;
  return (void *)yolk_test_impl;
}
