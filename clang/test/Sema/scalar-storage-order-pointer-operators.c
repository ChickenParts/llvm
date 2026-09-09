// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=c11 -fsyntax-only -verify %s
// RUN: %clang_cc1 -triple powerpc64-unknown-linux-gnu -std=c11 -fsyntax-only -verify %s

struct Shared {
  int value;
};

typedef struct Shared
    __attribute__((scalar_storage_order("big-endian"))) BigView;
typedef struct Shared
    __attribute__((scalar_storage_order("little-endian"))) LittleView;
typedef struct Shared NativeView;

int compare_views(BigView *big, LittleView *little) {
  int equal = big == little; // expected-warning {{comparison of distinct pointer types}}
  int ordered = big < little; // expected-warning {{comparison of distinct pointer types}}
  return equal + ordered;
}

long subtract_views(BigView *big, LittleView *little) {
  return big - little; // expected-error {{not pointers to compatible types}}
}

void *select_view(int condition, BigView *big, LittleView *little) {
  return condition ? big : little; // expected-error {{incompatible operand types}}
}

int same_view_operations(BigView *a, BigView *b, NativeView *native) {
  long distance = a - b;
  int equal = a == b;
  int null_equal = a == 0;
  int explicit_equal = a == (BigView *)native;
  BigView *selected = equal ? a : b;
  return (int)distance + null_equal + explicit_equal + (selected != 0);
}
